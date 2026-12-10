BeforeAll {
    $cmdletName = "Invoke-IshRemoteMcpHandleRequest"
    Write-Host ("`r`nLoading ISHRemote.PesterSetup.ps1 on PSVersion[" + $psversionTable.PSVersion + "] over BeforeAll-block for MyCommand[" + $cmdletName + "]...")
    . (Join-Path (Split-Path -Parent $PSCommandPath) "\..\..\ISHRemote.PesterSetup.ps1")
    	
	function Write-IshRemoteLog {
    param(
        [Parameter(Mandatory = $true)]        
        [object]$LogEntry
    )
	}

}

Describe "Invoke-IshRemoteMcpHandleRequest" -Skip:($PSVersionTable.PSVersion.Major -lt 7){
    Context "Method Initialize" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            $request = [PSCustomObject]@{
                id = 1
                method = "initialize"
                params = @{}
            }
            $toolsJson = '[]'
            $resourcesJson = '[]'
            $instructionsJson = '"test instructions"'
            $result = Invoke-IshRemoteMcpHandleRequest -Request $request -ToolsListJson $toolsJson -ResourcesListJson $resourcesJson -InstructionsJson $instructionsJson
        }
        It "Should return valid JSON" {
            { $result | ConvertFrom-Json } | Should -Not -Throw
        }
        It "Should return jsonrpc 2.0" {
            $json = $result | ConvertFrom-Json
            $json.jsonrpc | Should-Be "2.0"
        }
        It "Should return matching request id" {
            $json = $result | ConvertFrom-Json
            $json.id | Should-Be 1
        }
        It "Should contain protocolVersion" {
            $json = $result | ConvertFrom-Json
            $json.result.protocolVersion | Should-Be "2024-11-05"
        }
        It "Should contain capabilities" {
            $json = $result | ConvertFrom-Json
            $json.result.capabilities | Should-NotBeNull
        }
        It "Should contain instructions" {
            $json = $result | ConvertFrom-Json
            $json.result.instructions | Should-Be "test instructions"
        }
        It "Should contain serverInfo" {
            $json = $result | ConvertFrom-Json
            $json.result.serverInfo.name | Should-NotBeNull
            $json.result.serverInfo.version | Should-NotBeNull
        }
    }

    Context "Method Ping" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            $request = [PSCustomObject]@{
                id = 2
                method = "ping"
                params = @{}
            }
            $result = Invoke-IshRemoteMcpHandleRequest -Request $request -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""'
        }
        It "Should return valid JSON" {
            { $result | ConvertFrom-Json } | Should -Not -Throw
        }
        It "Should return jsonrpc 2.0" {
            $json = $result | ConvertFrom-Json
            $json.jsonrpc | Should-Be "2.0"
        }
        It "Should return matching request id" {
            $json = $result | ConvertFrom-Json
            $json.id | Should-Be 2
        }
        It "Should return empty result" {
            $json = $result | ConvertFrom-Json
            ($json.result | ConvertTo-Json -Compress) | Should-BeString '{}'
        }
    }

    Context "Method Tools/List" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            $request = [PSCustomObject]@{
                id = 3
                method = "tools/list"
                params = @{}
            }
            $toolsJson = '[{"name":"Get-IshFolder","description":"Test tool"}]'
            $result = Invoke-IshRemoteMcpHandleRequest -Request $request -ToolsListJson $toolsJson -ResourcesListJson '[]' -InstructionsJson '""'
        }
        It "Should return valid JSON" {
            { $result | ConvertFrom-Json } | Should -Not -Throw
        }
        It "Should return jsonrpc 2.0" {
            $json = $result | ConvertFrom-Json
            $json.jsonrpc | Should-Be "2.0"
        }
        It "Should return matching request id" {
            $json = $result | ConvertFrom-Json
            $json.id | Should-Be 3
        }
        It "Should contain tools list" {
            $json = $result | ConvertFrom-Json
            $json.result.tools | Should-NotBeNull
        }
    }

    Context "Method Tools/Call" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            $request = [PSCustomObject]@{
                id = 4
                method = "tools/call"
                params = @{
                    name = "Get-Date"
                    arguments = @{
                        Format = "yyyy-MM-dd"
                    }
                }
            }
            $result = Invoke-IshRemoteMcpHandleRequest -Request $request -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""'
        }
        It "Should return valid JSON" {
            { $result | ConvertFrom-Json } | Should -Not -Throw
        }
        It "Should return jsonrpc 2.0" {
            $json = $result | ConvertFrom-Json
            $json.jsonrpc | Should-Be "2.0"
        }
        It "Should return matching request id" {
            $json = $result | ConvertFrom-Json
            $json.id | Should-Be 4
        }
        It "Should contain result content" {
            $json = $result | ConvertFrom-Json
            $json.result.content | Should-NotBeNull
        }
        It "Should have content type text" {
            $json = $result | ConvertFrom-Json
            $json.result.content[0].type | Should-Be "text"
        }
        It "Should have isError false" {
            $json = $result | ConvertFrom-Json
            $json.result.isError | Should-Be $false
        }
    }

    Context "Method Tools/Call  with Error" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            $request = [PSCustomObject]@{
                id = 5
                method = "tools/call"
                params = @{
                    name = "Non-ExistentCommand"
                    arguments = @{}
                }
            }
            $result = Invoke-IshRemoteMcpHandleRequest -Request $request -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""'
        }
        It "Should return valid JSON" {
            { $result | ConvertFrom-Json } | Should -Not -Throw
        }
        It "Should return protocol error -32602 for unknown tool" {
            $json = $result | ConvertFrom-Json
            $json.error.code | Should-Be -32602
        }
    }

    Context "Method Tools/Call with tool execution error" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            $request = [PSCustomObject]@{
                id = 7
                method = "tools/call"
                params = @{
                    name = "Get-Date"
                    arguments = @{ NonExistingParameter = "x" }
                }
            }
            $result = Invoke-IshRemoteMcpHandleRequest -Request $request -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""'
        }
        It "Should have isError true so the LLM can self-correct" {
            $json = $result | ConvertFrom-Json
            $json.result.isError | Should-Be $true
        }
        It "Should describe the error in content" {
            $json = $result | ConvertFrom-Json
            $json.result.content[0].text | Should-NotBeNull
        }
    }

    Context "Modern era (2026-07-28)" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            function New-ModernRequest($id, $method, $params = @{}) {
                $params['_meta'] = @{ 'io.modelcontextprotocol/protocolVersion' = '2026-07-28' }
                [PSCustomObject]@{ id = $id; method = $method; params = [PSCustomObject]$params } |
                    ConvertTo-Json -Depth 10 | ConvertFrom-Json
            }
            $discover = Invoke-IshRemoteMcpHandleRequest -Request (New-ModernRequest 10 'server/discover') -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '"test instructions"' | ConvertFrom-Json
            $ping = Invoke-IshRemoteMcpHandleRequest -Request (New-ModernRequest 11 'ping') -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""' | ConvertFrom-Json
            $list = Invoke-IshRemoteMcpHandleRequest -Request (New-ModernRequest 12 'tools/list') -ToolsListJson '[{"name":"Get-IshFolder","title":"Get ISH Folder"}]' -ResourcesListJson '[]' -InstructionsJson '""' | ConvertFrom-Json
            $call = Invoke-IshRemoteMcpHandleRequest -Request (New-ModernRequest 13 'tools/call' @{ name = 'Get-Date'; arguments = @{ Format = 'yyyy' } }) -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""' | ConvertFrom-Json
            $callError = Invoke-IshRemoteMcpHandleRequest -Request (New-ModernRequest 14 'tools/call' @{ name = 'Get-Date'; arguments = @{ NonExistingParameter = 'x' } }) -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""' | ConvertFrom-Json
            $callUnknown = Invoke-IshRemoteMcpHandleRequest -Request (New-ModernRequest 15 'tools/call' @{ name = 'Non-ExistentCommand'; arguments = @{} }) -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""' | ConvertFrom-Json
        }
        It "server/discover returns supportedVersions" {
            $discover.result.supportedVersions | Should-Be "2026-07-28"
        }
        It "server/discover returns capabilities, caching hints and instructions" {
            $discover.result.resultType | Should-Be "complete"
            $discover.result.capabilities.tools | Should-NotBeNull
            $discover.result.ttlMs | Should-NotBeNull
            $discover.result.cacheScope | Should-Be "public"
            $discover.result.instructions | Should-Be "test instructions"
        }
        It "server/discover returns serverInfo in _meta" {
            $info = $discover.result._meta.'io.modelcontextprotocol/serverInfo'
            $info.name | Should-Be "ISHRemoteMcpServer"
            $info.version | Should-NotBeNull
        }
        It "ping returns resultType complete" {
            $ping.result.resultType | Should-Be "complete"
        }
        It "tools/list returns resultType complete with caching hints" {
            $list.result.resultType | Should-Be "complete"
            $list.result.ttlMs | Should-NotBeNull
            $list.result.cacheScope | Should-Be "public"
            $list.result.tools[0].title | Should-Be "Get ISH Folder"
        }
        It "tools/call returns resultType complete and isError false" {
            $call.result.resultType | Should-Be "complete"
            $call.result.isError | Should-Be $false
        }
        It "tools/call execution error returns isError true" {
            $callError.result.resultType | Should-Be "complete"
            $callError.result.isError | Should-Be $true
        }
        It "tools/call unknown tool returns -32602" {
            $callUnknown.error.code | Should-Be -32602
        }
    }

    Context "Unsupported protocol version" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            $request = '{"id":20,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"1900-01-01"}}}' | ConvertFrom-Json
            $json = Invoke-IshRemoteMcpHandleRequest -Request $request -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""' | ConvertFrom-Json
        }
        It "Should return error code -32022" {
            $json.error.code | Should-Be -32022
        }
        It "Should list supported versions and the requested one" {
            $json.error.data.supported | Should-Be "2026-07-28"
            $json.error.data.requested | Should-Be "1900-01-01"
        }
    }

    Context "Legacy era regression (dual-era)" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            $request = [PSCustomObject]@{ id = 21; method = "initialize"; params = @{} }
            $json = Invoke-IshRemoteMcpHandleRequest -Request $request -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""' | ConvertFrom-Json
        }
        It "initialize still returns protocolVersion 2024-11-05" {
            $json.result.protocolVersion | Should-Be "2024-11-05"
        }
        It "initialize returns ISHRemoteMcpServer serverInfo" {
            $json.result.serverInfo.name | Should-Be "ISHRemoteMcpServer"
        }
    }

    Context "Unknown Method" {
        BeforeAll {
            Mock -ModuleName ISHRemote Write-IshRemoteLog { }
            $request = [PSCustomObject]@{
                id = 6
                method = "unknown/method"
                params = @{}
            }
            $result = Invoke-IshRemoteMcpHandleRequest -Request $request -ToolsListJson '[]' -ResourcesListJson '[]' -InstructionsJson '""'
        }
        It "Should return valid JSON" {
            { $result | ConvertFrom-Json } | Should -Not -Throw
        }
        It "Should return error response" {
            $json = $result | ConvertFrom-Json
            $json.error | Should-NotBeNull
        }
        It "Should return error code -32601" {
            $json = $result | ConvertFrom-Json
            $json.error.code | Should-Be -32601
        }
        It "Should return 'Method not found' message" {
            $json = $result | ConvertFrom-Json
            $json.error.message | Should-Be "Method not found"
        }
    }
}

AfterAll {
    Write-Host ("Running "+$cmdletName+" Test Data and Variables cleanup")
}
