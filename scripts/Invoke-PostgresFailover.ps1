<#
.SYNOPSIS
Fences the old primary and promotes the standby. Run from the azd project folder with az and azd signed in.
.DESCRIPTION
Replication is asynchronous, so transactions not yet received by the standby are lost.
Failback is not automated.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param()

$ErrorActionPreference = 'Stop'

function Get-AzdValue([string]$Name) {
    $value = azd env get-value $Name
    if ($LASTEXITCODE -ne 0 -or -not $value) { throw "azd environment value '$Name' is missing. Run azd up first." }
    return $value
}

function Invoke-Az([string[]]$Arguments) {
    $output = & az @Arguments
    if ($LASTEXITCODE -ne 0) { throw "az $($Arguments -join ' ') failed." }
    return $output
}

$group = Get-AzdValue 'AZURE_RESOURCE_GROUP'
$primaryVm = Get-AzdValue 'primaryDbVmName'
$standbyVm = Get-AzdValue 'secondaryDbVmName'
$primaryNsg = Get-AzdValue 'primaryDbNsgName'

if (-not $PSCmdlet.ShouldProcess("$primaryVm -> $standbyVm", 'Deallocate the old primary and promote the standby')) { return }

# Fence first. Any failure stops the script before promotion.
Invoke-Az @('network', 'nsg', 'rule', 'create', '-g', $group, '--nsg-name', $primaryNsg, '-n', 'FenceOldPrimary',
    '--priority', '90', '--direction', 'Inbound', '--access', 'Deny', '--protocol', 'Tcp',
    '--source-address-prefixes', '*', '--destination-port-ranges', '5432', '-o', 'none')
# Persist the fence so a later azd provision does not remove it.
azd env set POSTGRES_FAILED_OVER true
if ($LASTEXITCODE -ne 0) { throw 'Could not persist POSTGRES_FAILED_OVER.' }
Invoke-Az @('vm', 'deallocate', '-g', $group, '-n', $primaryVm, '-o', 'none')
$state = Invoke-Az @('vm', 'get-instance-view', '-g', $group, '-n', $primaryVm, '--query',
    "instanceView.statuses[?starts_with(code, 'PowerState/')].code | [0]", '-o', 'tsv')
if ($state -ne 'PowerState/deallocated') { throw "Old primary is '$state', not deallocated. Not promoting." }

$promote = @'
$ErrorActionPreference = 'Stop'
$drive = (Get-Volume -FileSystemLabel pgdata).DriveLetter
if (-not $drive) { throw 'Standby data volume is missing.' }
$data = "${drive}:\pgdata"
if (-not (Test-Path "$data\PG_VERSION")) { throw 'Standby database is missing.' }
& 'C:\Program Files\PostgreSQL\server\bin\pg_ctl.exe' status -D $data
if ($LASTEXITCODE -ne 0) { throw 'Standby PostgreSQL service is not running.' }
if (Test-Path "$data\standby.signal") {
    & 'C:\Program Files\PostgreSQL\server\bin\pg_ctl.exe' promote -w -D $data
    if ($LASTEXITCODE -ne 0) { throw 'pg_ctl promote failed.' }
}
if (Test-Path "$data\standby.signal") { throw 'Standby remains in recovery.' }
Write-Output 'PROMOTED'
'@
$scriptFile = New-TemporaryFile
try {
    Set-Content -Path $scriptFile -Value $promote
    $result = Invoke-Az @('vm', 'run-command', 'invoke', '-g', $group, '-n', $standbyVm,
        '--command-id', 'RunPowerShellScript', '--scripts', "@$($scriptFile.FullName)",
        '--query', 'value[].message', '-o', 'tsv')
} finally {
    Remove-Item $scriptFile -Force
}
if (($result -join "`n") -notmatch '(?m)^PROMOTED\s*$') { throw "Promotion not confirmed: $($result -join "`n")" }

Write-Output "Standby $standbyVm is now the primary. Keep $primaryVm deallocated; the apps reconnect automatically."
