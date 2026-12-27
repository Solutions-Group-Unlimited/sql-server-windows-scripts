# What it does: searches the SQL Server or Agent error logs of several instances.
# Needs:        Windows PowerShell 5.1 and the SqlServer module (Install-Module SqlServer)
# Permissions:  sysadmin or securityadmin; on SQL Server 2022 and later VIEW ANY ERROR LOG
# Changes:      nothing on the servers; writes a CSV report on this PC
# Explanation:  https://www.solutionsgroupunlimited.com/guides/read-sql-server-error-logs-from-multiple-instances
# Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

param(
    [string[]]$ServerInstance = @('SQL01', 'SQL02', 'SQL03\SALES'),
    [string]$Search           = 'Login failed',     # empty = every line
    [int[]]$LogNumber         = @(0, 1),            # 0 = current log, 1 = the one before, ...
    [ValidateSet(1, 2)][int]$Product = 1,           # 1 = SQL Server, 2 = SQL Server Agent
    [string]$CsvPath          = "$env:USERPROFILE\Desktop\SqlErrorLogSearch.csv",
    [switch]$TrustServerCertificate                 # only for servers with a self-signed certificate, on a network you trust
)
Import-Module SqlServer -ErrorAction Stop

# The search string goes into the T-SQL as a literal, so double any single quote in it.
$p3     = if ($Search) { "N'" + $Search.Replace("'", "''") + "'" } else { 'NULL' }
$found  = [System.Collections.Generic.List[object]]::new()
$failed = [System.Collections.Generic.List[object]]::new()

foreach ($instance in $ServerInstance) {
    foreach ($n in $LogNumber) {
        # Always pass the product number: with NULL there, sp_readerrorlog ignores the search string.
        $query = "EXECUTE sys.sp_readerrorlog $n, $Product, $p3;"
        try {
            $rows = Invoke-Sqlcmd -ServerInstance $instance -Database master -Query $query `
                                  -QueryTimeout 300 -TrustServerCertificate:$TrustServerCertificate -ErrorAction Stop
        }
        catch {
            $failed.Add([pscustomobject]@{ Instance = $instance; Log = $n; Error = $_.Exception.Message })
            continue
        }
        foreach ($r in $rows) {
            $found.Add([pscustomobject]@{
                Time     = $r.LogDate
                Instance = $instance
                Log      = $n
                Process  = $r.ProcessInfo
                Text     = $r.Text
            })
        }
    }
}

$sorted = $found | Sort-Object Time -Descending
$sorted | Format-Table Time, Instance, Process, Text -AutoSize -Wrap
$sorted | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8
"{0} lines from {1} instances written to {2}" -f $found.Count, $ServerInstance.Count, $CsvPath

foreach ($f in $failed) { Write-Warning "$($f.Instance), log $($f.Log): $($f.Error)" }
