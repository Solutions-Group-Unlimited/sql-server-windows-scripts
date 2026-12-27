# What it does: compares linked servers and their login mappings between a reference server and others.
# Needs:        Windows PowerShell 5.1 and the SqlServer module (Install-Module SqlServer), linked-servers.sql (same folder), SQL Server 2017 or later
# Permissions:  sysadmin (a login with less may see fewer linked servers)
# Changes:      nothing on the servers; writes a CSV report on this PC
# Explanation:  https://www.solutionsgroupunlimited.com/guides/compare-linked-servers-between-sql-servers
# Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

param(
    [string]$Reference = 'SQL01',                    # the server whose linked servers are "right"
    [string[]]$Compare = @('SQL02', 'SQL03\DR'),     # the servers to check against it
    [string]$QueryFile = (Join-Path $PSScriptRoot 'linked-servers.sql'),
    [string]$CsvPath   = "$env:USERPROFILE\Desktop\LinkedServerCompare.csv",
    [switch]$TrustServerCertificate                  # needed with SqlServer module 22+ when servers use a self-signed certificate
)
Import-Module SqlServer -ErrorAction Stop
$query  = Get-Content -Path $QueryFile -Raw
$connect = @{}
if ($TrustServerCertificate) { $connect.TrustServerCertificate = $true }
$fields = 'product', 'provider', 'data_source', 'location', 'catalog', 'provider_string',
          'connect_timeout', 'query_timeout', 'data_access', 'rpc', 'rpc_out',
          'collation_compatible', 'use_remote_collation', 'collation_name',
          'lazy_schema_validation', 'remote_proc_transaction_promotion', 'login_mappings'

function Get-LinkedServers([string]$Instance) {
    $map = @{}                                       # linked server name -> its row (names compare case-insensitively)
    foreach ($row in Invoke-Sqlcmd -ServerInstance $Instance -Database master -Query $query -QueryTimeout 120 -ErrorAction Stop @connect) {
        $map[$row.linked_server] = $row
    }
    $map
}

$ref = Get-LinkedServers $Reference
$result = foreach ($server in $Compare) {
    try   { $other = Get-LinkedServers $server }
    catch { Write-Warning "${server}: $($_.Exception.Message)"; continue }

    foreach ($name in (@($ref.Keys) + @($other.Keys) | Sort-Object -Unique)) {
        $a = $ref[$name]; $b = $other[$name]
        $details = ''
        $status = if (-not $b) { "Missing on $server" }
                  elseif (-not $a) { "Only on $server" }
                  else {
                      $diff = foreach ($f in $fields) {
                          if ("$($a.$f)" -ne "$($b.$f)") {
                              if ($f -eq 'provider_string') { 'provider_string (values hidden)' }   # may hold a password
                              else { "${f}: '$($a.$f)' vs '$($b.$f)'" }
                          }
                      }
                      if ($diff) { $details = $diff -join '; '; 'Different' } else { 'Same' }
                  }
        [pscustomobject]@{ LinkedServer = $name; Reference = $Reference; Server = $server; Status = $status; Details = $details }
    }
}

$result | Where-Object Status -ne 'Same' | Format-Table -AutoSize -Wrap
$result | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8
"{0} linked servers compared, {1} not the same; all rows in {2}" -f @($result).Count, @($result | Where-Object Status -ne 'Same').Count, $CsvPath
