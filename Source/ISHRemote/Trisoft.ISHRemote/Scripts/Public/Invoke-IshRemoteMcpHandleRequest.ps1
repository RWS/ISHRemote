<#
.DESCRIPTION
  Processes incoming MCP requests including initialize, server/discover, ping, tools/list, and tools/call methods.
  Returns formatted JSON-RPC 2.0 responses for each request type.
  The server is dual-era: requests carrying _meta["io.modelcontextprotocol/protocolVersion"] are answered as
  stateless MCP 2026-07-28, while the legacy initialize handshake keeps answering protocol version 2024-11-05.
#>
function Invoke-IshRemoteMcpHandleRequest {
    param(
        [object]$Request,
        [string]$ToolsListJson,
        [string]$ResourcesListJson,
        [string]$InstructionsJson
    )

    $modernVersion = "2026-07-28"
    $supportedVersions = @($modernVersion)
    $versionMetaKey = "io.modelcontextprotocol/protocolVersion"
    $idJson = $Request.id | ConvertTo-Json -Depth 10 -Compress

    # Module version for serverInfo, falls back when the module is not loaded by name (e.g. dot-sourced)
    $serverVersion = "0.0.0"
    $ishRemoteModule = Get-Module -Name ISHRemote | Select-Object -First 1
    if ($ishRemoteModule) { $serverVersion = $ishRemoteModule.Version.ToString() }
    $serverInfo = [ordered]@{ name = "ISHRemoteMcpServer"; version = $serverVersion }

    # Era detection: a per-request protocol version in _meta means modern, otherwise legacy (initialize handshake)
    $requestedVersion = $null
    if ($Request.method -ne "initialize" -and
        $null -ne $Request.PSObject.Properties['params'] -and $null -ne $Request.params -and
        $null -ne $Request.params.PSObject.Properties['_meta'] -and $null -ne $Request.params._meta -and
        $null -ne $Request.params._meta.PSObject.Properties[$versionMetaKey]) {
        $requestedVersion = [string]$Request.params._meta.$versionMetaKey
    }
    $isModern = $null -ne $requestedVersion

    if ($isModern -and $requestedVersion -notin $supportedVersions) {
        $errorResponse = [ordered]@{
            jsonrpc = "2.0"
            id      = $Request.id
            error   = [ordered]@{
                code    = -32022
                message = "Unsupported protocol version"
                data    = [ordered]@{ supported = @($supportedVersions); requested = $requestedVersion }
            }
        }
        return ($errorResponse | ConvertTo-Json -Depth 10 -Compress)
    }

    # Initialize Method (legacy era)
    if ($Request.method -eq "initialize") {
        $serverInfoJson = $serverInfo | ConvertTo-Json -Compress
        $response = '{"jsonrpc":"2.0","id":' + $idJson + ',"result":{"protocolVersion":"2024-11-05","capabilities":{"tools":{"listChanged":false}},"instructions":' + $InstructionsJson + ',"serverInfo":' + $serverInfoJson + '}}'
        return $response
    }

    # Server/Discover Method (modern era)
    if ($Request.method -eq "server/discover") {
        $serverInfoJson = $serverInfo | ConvertTo-Json -Compress
        $supportedJson = ConvertTo-Json -InputObject @($supportedVersions) -Compress
        $response = '{"jsonrpc":"2.0","id":' + $idJson + ',"result":{"resultType":"complete","supportedVersions":' + $supportedJson + ',"capabilities":{"tools":{"listChanged":false}},"_meta":{"io.modelcontextprotocol/serverInfo":' + $serverInfoJson + '},"instructions":' + $InstructionsJson + ',"ttlMs":3600000,"cacheScope":"public"}}'
        return $response
    }

    # Ping Method
    if ($Request.method -eq "ping") {
        $pingResult = [ordered]@{}
        if ($isModern) { $pingResult.resultType = "complete" }
        $pingResponse = [ordered]@{
            jsonrpc = "2.0"
            id      = $Request.id
            result  = $pingResult
        }

        $response = $pingResponse | ConvertTo-Json -Depth 10 -Compress
        return $response
    }

    # Tools/List Method
    if ($Request.method -eq "tools/list") {

        $modernFields = ''
        if ($isModern) { $modernFields = '"resultType":"complete",' }
        $cachingFields = ''
        if ($isModern) { $cachingFields = ',"ttlMs":3600000,"cacheScope":"public"' }
        $response = '{"jsonrpc":"2.0","id":' + $idJson + ',"result":{' + $modernFields + '"tools":' + $ToolsListJson + $cachingFields + '}}'

        # Use the Write-IshRemoteLog function correctly with a hashtable
        Write-IshRemoteLog -LogEntry @{
            RequestId   = $Request.id
            Method      = $Request.method
            FullRequest = ($Request | ConvertTo-Json -Depth 10 -Compress) # Keep as string if preferred, or parse if needed elsewhere
            ToolsList   = $ToolsListJson # Keep as string
        }

        return $response
    }

    # Tools/Call Method
    if ($Request.method -eq "tools/call") {
        $toolName = $Request.params.name
        $targetArgs = $Request.params.arguments | ConvertTo-Json -Depth 10 | ConvertFrom-Json -Depth 10 -AsHashtable
        if ($null -eq $targetArgs) { $targetArgs = @{} }

        # Unknown tool is a protocol error, not a tool execution error
        $toolCommand = $null
        if (-not [string]::IsNullOrEmpty($toolName)) {
            $toolCommand = Get-Command -Name $toolName -ErrorAction Ignore | Select-Object -First 1
        }
        if ($null -eq $toolCommand) {
            Write-IshRemoteLog -LogEntry @{
                Level     = 'Error'
                Message   = "Unknown tool [$toolName]"
                RequestId = $Request.id
                Method    = $Request.method
                ToolName  = $toolName
            }
            $errorResponse = [ordered]@{
                jsonrpc = "2.0"
                id      = $Request.id
                error   = [ordered]@{ code = -32602; message = "Unknown tool: $toolName" }
            }
            return ($errorResponse | ConvertTo-Json -Depth 10 -Compress)
        }

        $result = $null
        $isError = $false
        try {
            # Promote non-terminating errors, so the LLM gets them as actionable feedback
            $ErrorActionPreference = 'Stop'
            $result = & $toolName @targetArgs
        }
        catch {
            $isError = $true
            $result = "Error invoking tool [$toolName]: $_"
            Write-IshRemoteLog -LogEntry @{
                Level      = 'Error'
                Message    = $result
                RequestId  = $Request.id
                Method     = $Request.method
                ToolName   = $toolName
                Arguments  = $targetArgs
            }
        }

        # Log structured data
        Write-IshRemoteLog -LogEntry @{
            RequestId = $Request.id
            Method    = $Request.method
            ToolName  = $toolName
            Arguments = $targetArgs
            Result    = $result
            # FullRequest = $Request # Optionally include the full Request if needed, can be large
        }

        # TODO if $result holds a cmdlet error like 'Find-IshUser: [-102001]...' or PowerShell errors like 'ParseError'
        # then add 'see docs://tools for more information' to instruct the LLM to download this McpResource for proper usage

        $callResult = [ordered]@{}
        if ($isModern) { $callResult.resultType = "complete" }
        $callResult.content = @(
            [ordered]@{
                type = "text"
                text = $result | Out-String
            }
        )
        $callResult.isError = $isError
        $response = [ordered]@{
            jsonrpc = "2.0"
            id      = $Request.id
            result  = $callResult
        }

        return ($response | ConvertTo-Json -Depth 10 -Compress)
    }

    # Unknown Method Error
    $response = '{"jsonrpc":"2.0","id":' + $idJson + ',"error":{"code":-32601,"message":"Method not found"}}'

    return $response
}
