$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path $PSScriptRoot '../scripts/Invoke-PostgresFailover.ps1'

function global:azd {
    $global:LASTEXITCODE = 0
    if ($args[0] -eq 'env' -and $args[1] -eq 'get-value') { return "test-$($args[2])" }
}

function global:az {
    $call = $args -join ' '
    $global:failoverTestCalls.Add($call)
    $global:LASTEXITCODE = 0
    if ($args[1] -eq 'deallocate' -and $global:failoverTestScenario -eq 'deallocation-failed') {
        $global:LASTEXITCODE = 1
    }
    if ($args[1] -eq 'get-instance-view') {
        if ($global:failoverTestScenario -eq 'still-running') { return 'PowerState/running' }
        return 'PowerState/deallocated'
    }
    if ($args[1] -eq 'run-command') {
        if ($global:failoverTestScenario -eq 'unconfirmed') { return 'Promotion failed.' }
        return "Run command output:`nPROMOTED"
    }
}

try {
    foreach ($global:failoverTestScenario in 'deallocation-failed', 'still-running', 'unconfirmed', 'success') {
        $global:failoverTestCalls = [System.Collections.Generic.List[string]]::new()
        $failed = $false
        try { & $scriptPath -Confirm:$false | Out-Null } catch {
            if ($global:failoverTestScenario -eq 'success') { throw }
            $failed = $true
        }
        if ($failed -ne ($global:failoverTestScenario -ne 'success')) { throw "Unexpected result for $global:failoverTestScenario." }
        $promotionCalls = @($global:failoverTestCalls | Where-Object { $_ -like 'vm run-command invoke*' })
        if ($global:failoverTestScenario -in 'deallocation-failed', 'still-running' -and $promotionCalls.Count) {
            throw "Promotion attempted before fencing completed: $global:failoverTestScenario."
        }
        if ($global:failoverTestScenario -eq 'success') {
            if ($promotionCalls.Count -ne 1 -or $global:failoverTestCalls[0] -notlike 'network nsg rule create*' -or
                $global:failoverTestCalls[1] -notlike 'vm deallocate*' -or $global:failoverTestCalls[2] -notlike 'vm get-instance-view*') {
                throw 'Fencing and promotion ran out of order.'
            }
        }
    }
    $global:failoverTestCalls.Clear()
    & $scriptPath -WhatIf | Out-Null
    if ($global:failoverTestCalls.Count) { throw 'WhatIf modified Azure resources.' }
    Write-Output 'Failover guards and ordering passed.'
} finally {
    Remove-Item Function:\az, Function:\azd
    Remove-Variable failoverTestCalls, failoverTestScenario -Scope Global
}
