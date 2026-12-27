# What it does: compares global trace flags and -T startup parameters across instances.
# Needs:        Windows PowerShell 5.1, Windows authentication
# Permissions:  a login on each instance; reading the startup parameters needs VIEW SERVER STATE
# Changes:      nothing
# Explanation:  https://www.solutionsgroupunlimited.com/guides/compare-trace-flags-between-sql-server-instances
# Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

<#
.SYNOPSIS
  Compare trace flags (on now, global) and startup -T parameters across SQL Server instances. Read-only.
.EXAMPLE
  .\Compare-TraceFlags.ps1 -Instance 'SQL01','SQL02','SQL03\REPORTING'
#>
param(
    [Parameter(Mandatory)][string[]]$Instance
)

function Get-TraceFlagState {
    param([string]$Instance)

    $cs = "Server=$Instance;Database=master;Integrated Security=SSPI;TrustServerCertificate=True;Connect Timeout=10;Application Name=TraceFlagCheck"
    $conn = New-Object System.Data.SqlClient.SqlConnection $cs
    try {
        $conn.Open()
        $now = [System.Collections.Generic.HashSet[int]]::new()
        $startup = [System.Collections.Generic.HashSet[int]]::new()

        # On now: global flags (Global = 1)
        $cmd = $conn.CreateCommand()
        $cmd.CommandText = 'DBCC TRACESTATUS(-1) WITH NO_INFOMSGS;'
        $r = $cmd.ExecuteReader()
        while ($r.Read()) {
            if ($r['Global'] -eq 1 -and $r['Status'] -eq 1) { [void]$now.Add([int]$r['TraceFlag']) }
        }
        $r.Close()

        # Set at startup: -T<number> entries in the startup parameters (capital T only)
        $cmd.CommandText = @"
SELECT CONVERT(nvarchar(4000), value_data)
FROM sys.dm_server_registry
WHERE registry_key LIKE N'%\Parameters' AND value_name LIKE N'SQLArg%';
"@
        $r = $cmd.ExecuteReader()
        while ($r.Read()) {
            $v = [string]$r[0]   # value_data carries a trailing padding character, so do not anchor the end
            if ($v -cmatch '^-T(\d+)') { [void]$startup.Add([int]$Matches[1]) }
        }
        $r.Close()

        [pscustomobject]@{ Instance = $Instance; Now = $now; Startup = $startup; Error = $null }
    }
    catch {
        [pscustomobject]@{ Instance = $Instance; Now = $null; Startup = $null; Error = $_.Exception.Message }
    }
    finally { $conn.Dispose() }
}

$states = foreach ($i in $Instance) { Get-TraceFlagState -Instance $i }

foreach ($s in $states | Where-Object Error) {
    Write-Warning "$($s.Instance): $($s.Error)"
}
$ok = @($states | Where-Object { -not $_.Error })
if ($ok.Count -eq 0) { return }

$all = $ok | ForEach-Object { $_.Now; $_.Startup } | Sort-Object -Unique
$rows = foreach ($flag in $all) {
    $row = [ordered]@{ Flag = $flag }
    foreach ($s in $ok) {
        $n = $s.Now.Contains([int]$flag); $t = $s.Startup.Contains([int]$flag)
        $row[$s.Instance] = if ($n -and $t) { 'on' }
                            elseif ($n)     { 'on now, not at startup' }
                            elseif ($t)     { 'at startup, not on now' }
                            else            { 'off' }
    }
    $same = ($ok | ForEach-Object { $row[$_.Instance] } | Sort-Object -Unique).Count -eq 1
    $row['Differs'] = -not $same
    [pscustomobject]$row
}
$rows | Format-Table -AutoSize
if (-not ($rows | Where-Object Differs)) { Write-Host 'All instances match.' }
