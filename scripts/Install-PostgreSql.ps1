# Runs on each database VM as SYSTEM (Azure Run Command, Windows PowerShell 5.1).
# Safe to re-run: a completed node is never re-initialized, so a promoted standby is not overwritten.
param(
    [Parameter(Mandatory)][ValidateSet('Primary', 'Standby')][string]$Role,
    [Parameter(Mandatory)][ValidatePattern('^https://get\.enterprisedb\.com/postgresql/postgresql-18\.[0-9]+-[0-9]+-windows-x64\.exe$')][string]$InstallerUrl,
    [Parameter(Mandatory)][ValidatePattern('^[a-fA-F0-9]{64}$')][string]$InstallerSha256,
    [string]$PrimaryIp = '10.0.2.4',
    [string]$StandbyIp = '10.1.2.4',
    [string]$AppSubnets = '10.0.0.0/23,10.1.0.0/23',
    [Parameter(Mandatory)][string]$AdminPassword,
    [Parameter(Mandatory)][string]$ReplicationPassword,
    [Parameter(Mandatory)][string]$AppPassword
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$serviceName = 'postgresql'
$prefix = 'C:\Program Files\PostgreSQL\server'
$bin = "$prefix\bin"
$slot = 'standby_slot'

# The passwords are embedded in SQL, an installer option file and connection strings.
foreach ($password in $AdminPassword, $ReplicationPassword, $AppPassword) {
    if ($password -notmatch '^[A-Za-z0-9!@#%*_+=.\-]{12,64}$') {
        throw 'PostgreSQL passwords must be 12-64 characters from: A-Z a-z 0-9 ! @ # % * _ + = . -'
    }
}

function Invoke-Native([string]$File, [string[]]$Arguments) {
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$(Split-Path $File -Leaf) failed with exit code $LASTEXITCODE." }
}

function Invoke-Sql([string]$Sql) {
    try {
        $env:PGPASSWORD = $AdminPassword
        # SQL goes through stdin so passwords never appear on a command line.
        $result = $Sql | & "$bin\psql.exe" -X -q -t -A -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres -f -
        if ($LASTEXITCODE -ne 0) { throw "psql failed with exit code $LASTEXITCODE." }
        return $result
    } finally {
        Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    }
}

function Get-DataDrive {
    $volume = Get-Volume -FileSystemLabel 'pgdata' -ErrorAction SilentlyContinue
    if (-not $volume) {
        $disks = @(Get-Disk | Where-Object { $_.PartitionStyle -eq 'RAW' -and $_.Size -eq 1TB })
        if ($disks.Count -ne 1) { throw "Expected one uninitialized 1-TiB data disk, found $($disks.Count)." }
        $volume = $disks[0] |
            Initialize-Disk -PartitionStyle GPT -PassThru |
            New-Partition -AssignDriveLetter -UseMaximumSize |
            Format-Volume -FileSystem NTFS -NewFileSystemLabel 'pgdata' -AllocationUnitSize 65536 -Confirm:$false
    }
    return "$($volume.DriveLetter):"
}

function Install-Server([string]$DataDir) {
    if (Get-Service $serviceName -ErrorAction SilentlyContinue) { return }

    $work = 'C:\pg-bootstrap'
    New-Item -ItemType Directory -Force $work | Out-Null
    Invoke-Native icacls.exe @($work, '/inheritance:r', '/grant:r',
        '*S-1-5-18:(OI)(CI)F', '*S-1-5-32-544:(OI)(CI)F') | Out-Null
    $installer = "$work\postgresql-installer.exe"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    for ($attempt = 1; ; $attempt++) {
        try {
            Invoke-WebRequest -Uri $InstallerUrl -OutFile $installer -UseBasicParsing
            break
        } catch {
            if ($attempt -ge 5) { throw }
            Start-Sleep -Seconds (15 * $attempt)
        }
    }

    if ((Get-FileHash $installer -Algorithm SHA256).Hash -ne $InstallerSha256) {
        throw 'PostgreSQL installer SHA-256 does not match the supplied EDB checksum.'
    }
    $signature = Get-AuthenticodeSignature $installer
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'EnterpriseDB') {
        throw "Installer signature check failed: $($signature.Status) $($signature.SignerCertificate.Subject)"
    }

    $options = "$work\install.options"
    try {
        New-Item -ItemType File -Force $options | Out-Null
        Invoke-Native icacls.exe @($options, '/inheritance:r', '/grant:r', '*S-1-5-18:F', '*S-1-5-32-544:F') | Out-Null
        Set-Content -Path $options -Encoding Ascii -Value @(
            'mode=unattended'
            'unattendedmodeui=none'
            "prefix=$prefix"
            "datadir=$DataDir"
            "superpassword=$AdminPassword"
            "servicename=$serviceName"
            'serverport=5432'
            'enable_acledit=1'
            'disable-components=pgAdmin,stackbuilder'
        )
        $process = Start-Process $installer -ArgumentList '--optionfile', $options -Wait -PassThru
        if ($process.ExitCode -ne 0) { throw "PostgreSQL installer exit code $($process.ExitCode). See install-postgresql.log in %TEMP%." }
    } finally {
        if (Test-Path $options) { Remove-Item $options -Force }
    }
}

function New-ServerCertificate([string]$DataDir) {
    if ((Test-Path "$DataDir\server.crt") -and (Test-Path "$DataDir\server.key")) { return }
    # Windows supplies the certificate tools; EDB does not guarantee an openssl CLI.
    $certificate = New-SelfSignedCertificate -DnsName $env:COMPUTERNAME -CertStoreLocation Cert:\LocalMachine\My `
        -KeyAlgorithm RSA -KeyLength 2048 -KeyExportPolicy Exportable `
        -Provider 'Microsoft Software Key Storage Provider' -NotAfter (Get-Date).AddDays(825)
    $key = $null
    try {
        $key = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($certificate)
        $privateBytes = $key.Key.Export([System.Security.Cryptography.CngKeyBlobFormat]::Pkcs8PrivateBlob)
        $certificateBytes = $certificate.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Cert)
        $format = [Base64FormattingOptions]::InsertLineBreaks
        Set-Content "$DataDir\server.key" -Encoding Ascii -Value (
            "-----BEGIN PRIVATE KEY-----`r`n" + [Convert]::ToBase64String($privateBytes, $format) + "`r`n-----END PRIVATE KEY-----")
        Set-Content "$DataDir\server.crt" -Encoding Ascii -Value (
            "-----BEGIN CERTIFICATE-----`r`n" + [Convert]::ToBase64String($certificateBytes, $format) + "`r`n-----END CERTIFICATE-----")
    } finally {
        if ($key) { $key.Dispose() }
        Remove-Item "Cert:\LocalMachine\My\$($certificate.Thumbprint)"
    }
}

function Set-DataDirAcl([string]$DataDir) {
    $account = (Get-CimInstance Win32_Service -Filter "Name='$serviceName'").StartName
    if (-not $account) { throw 'Cannot determine the PostgreSQL service account.' }
    $sid = ([System.Security.Principal.NTAccount]$account).Translate([System.Security.Principal.SecurityIdentifier]).Value
    Invoke-Native icacls.exe @($DataDir, '/inheritance:r', '/grant:r', "*${sid}:(OI)(CI)F",
        '*S-1-5-18:(OI)(CI)F', '*S-1-5-32-544:(OI)(CI)F') | Out-Null
    Invoke-Native icacls.exe @("$DataDir\*", '/reset', '/T', '/Q') | Out-Null
}

$drive = Get-DataDrive
$dataDir = "$drive\pgdata"
$marker = "$drive\bootstrap-complete.txt"

if (-not (Get-NetFirewallRule -Name 'PostgreSQL-5432' -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name 'PostgreSQL-5432' -DisplayName 'PostgreSQL 5432' -Direction Inbound -Protocol TCP `
        -LocalPort 5432 -Action Allow -RemoteAddress (@($AppSubnets -split ',') + $PrimaryIp + $StandbyIp) | Out-Null
}

if (Test-Path $marker) {
    Start-Service $serviceName
    Write-Output "PostgreSQL $Role already configured; nothing changed."
    return
}

Install-Server $dataDir

if ($Role -eq 'Primary') {
    if (Test-Path "$dataDir\standby.signal") { throw 'Primary is in standby mode; bootstrap cannot perform failback.' }
    Set-DataDirAcl $dataDir
    New-ServerCertificate $dataDir
    Set-Content -Path "$dataDir\ha.conf" -Encoding Ascii -Value @(
        "listen_addresses = '*'"
        'ssl = on'
        "password_encryption = 'scram-sha-256'"
        'wal_level = replica'
        'wal_log_hints = on'
        'max_wal_senders = 10'
        'max_replication_slots = 10'
        "max_slot_wal_keep_size = '50GB'"
        'hot_standby = on'
    )
    if (-not (Select-String -Path "$dataDir\postgresql.conf" -SimpleMatch "include = 'ha.conf'" -Quiet)) {
        Add-Content -Path "$dataDir\postgresql.conf" -Encoding Ascii -Value "include = 'ha.conf'"
    }

    $hba = @(
        'host    all            all         127.0.0.1/32    scram-sha-256'
        'host    all            all         ::1/128         scram-sha-256'
    )
    foreach ($subnet in $AppSubnets -split ',') { $hba += "hostssl manufacturing  app_user    $subnet    scram-sha-256" }
    foreach ($ip in $PrimaryIp, $StandbyIp) { $hba += "hostssl replication    replicator  $ip/32    scram-sha-256" }
    Set-Content -Path "$dataDir\pg_hba.conf" -Encoding Ascii -Value $hba

    Set-DataDirAcl $dataDir
    Restart-Service $serviceName

    foreach ($account in @(
            @{ Name = 'app_user'; Options = 'LOGIN'; Password = $AppPassword },
            @{ Name = 'replicator'; Options = 'LOGIN REPLICATION'; Password = $ReplicationPassword })) {
        if (-not (Invoke-Sql "SELECT 1 FROM pg_roles WHERE rolname = '$($account.Name)';")) {
            Invoke-Sql "CREATE ROLE $($account.Name);"
        }
        Invoke-Sql "ALTER ROLE $($account.Name) WITH $($account.Options) PASSWORD '$($account.Password)';"
    }
    if (-not (Invoke-Sql "SELECT 1 FROM pg_database WHERE datname = 'manufacturing';")) {
        Invoke-Sql 'CREATE DATABASE manufacturing OWNER app_user;'
    }
    Invoke-Sql "SELECT pg_create_physical_replication_slot('$slot') WHERE NOT EXISTS (SELECT 1 FROM pg_replication_slots WHERE slot_name = '$slot');" | Out-Null
} else {
    Stop-Service $serviceName
    $original = "$drive\installer-cluster"
    $copyStarted = "$drive\basebackup-started.txt"
    if (-not (Test-Path $copyStarted)) {
        if (Test-Path $original) { throw 'Installer cluster already exists; inspect the interrupted bootstrap before retrying.' }
        # Preserve the empty installer cluster instead of deleting any database files.
        Move-Item $dataDir $original
        Set-Content $copyStarted -Encoding Ascii -Value 'Do not overwrite an interrupted or promoted standby.'
        try {
            $env:PGPASSWORD = $ReplicationPassword
            $env:PGSSLMODE = 'require'
            Invoke-Native "$bin\pg_basebackup.exe" @('-h', $PrimaryIp, '-U', 'replicator', '-D', $dataDir,
                '-X', 'stream', '-S', $slot, '-c', 'fast', '-R')
        } finally {
            Remove-Item Env:PGPASSWORD, Env:PGSSLMODE -ErrorAction SilentlyContinue
        }
    }
    if (-not (Test-Path "$dataDir\standby.signal")) {
        throw 'Base backup is incomplete or this node was promoted. Refusing to overwrite it; inspect the VM.'
    }
    if (-not (Select-String "$dataDir\postgresql.auto.conf" -Pattern '^primary_conninfo\s*=' -Quiet)) {
        throw 'Base backup has no replication connection configuration; inspect the VM before retrying.'
    }
    Set-DataDirAcl $dataDir
    Start-Service $serviceName

    if ((Invoke-Sql 'SELECT pg_is_in_recovery();') -ne 't') { throw 'Standby did not start in recovery mode.' }
    $streaming = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        if ((Invoke-Sql "SELECT status FROM pg_stat_wal_receiver;") -eq 'streaming') {
            $streaming = $true
            break
        }
        Start-Sleep -Seconds 2
    }
    if (-not $streaming) { throw 'Standby started but did not establish streaming replication.' }
}

Set-Content -Path $marker -Encoding Ascii -Value "$Role $(Get-Date -Format o)"
Write-Output "PostgreSQL $Role configured."
