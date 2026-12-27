# What it does: compares Agent jobs (settings, steps, schedules) between a reference server and others.
# Needs:        Windows PowerShell 5.1 and the SqlServer module (Install-Module SqlServer), agent-job-hashes.sql (same folder), SQL Server 2017 or later
# Permissions:  sysadmin, or SELECT on the msdb job tables
# Changes:      nothing on the servers; writes a CSV report on this PC
# Explanation:  https://www.solutionsgroupunlimited.com/guides/compare-sql-agent-jobs-between-servers
# Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

param(
    [string]$Reference = 'SQL01',                    # the server whose jobs are "right"
    [string[]]$Compare = @('SQL02', 'SQL03\DR'),     # the servers to check against it
    [string]$QueryFile = (Join-Path $PSScriptRoot 'agent-job-hashes.sql'),
    [string]$CsvPath   = "$env:USERPROFILE\Desktop\AgentJobCompare.csv",
    [switch]$TrustServerCertificate                  # needed with SqlServer module 22+ when servers use a self-signed certificate
)
Import-Module SqlServer -ErrorAction Stop
$query = Get-Content -Path $QueryFile -Raw
$connect = @{}
if ($TrustServerCertificate) { $connect.TrustServerCertificate = $true }

function Get-JobHashes([string]$Instance) {
    $map = @{}                                       # job name -> its hashes (names compare case-insensitively)
    foreach ($row in Invoke-Sqlcmd -ServerInstance $Instance -Database msdb -Query $query -QueryTimeout 120 -ErrorAction Stop @connect) {
        $map[$row.job_name] = $row
    }
    $map
}

$ref = Get-JobHashes $Reference
$result = foreach ($server in $Compare) {
    try   { $other = Get-JobHashes $server }
    catch { Write-Warning "${server}: $($_.Exception.Message)"; continue }

    foreach ($name in (@($ref.Keys) + @($other.Keys) | Sort-Object -Unique)) {
        $a = $ref[$name]; $b = $other[$name]
        $status = if (-not $b) { "Missing on $server" }
                  elseif (-not $a) { "Only on $server" }
                  else {
                      $diff = @()
                      if ($a.header_hash    -ne $b.header_hash)    { $diff += 'job settings' }
                      if ($a.steps_hash     -ne $b.steps_hash)     { $diff += 'steps' }
                      if ($a.schedules_hash -ne $b.schedules_hash) { $diff += 'schedules' }
                      if ($diff) { 'Different: ' + ($diff -join ', ') } else { 'Same' }
                  }
        [pscustomobject]@{ Job = $name; Reference = $Reference; Server = $server; Status = $status }
    }
}

$result | Where-Object Status -ne 'Same' | Format-Table -AutoSize
$result | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8
"{0} jobs compared, {1} not the same; all rows in {2}" -f @($result).Count, @($result | Where-Object Status -ne 'Same').Count, $CsvPath
