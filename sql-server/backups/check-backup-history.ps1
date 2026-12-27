# What it does: flags databases whose full, differential or log backups are too old, across several instances.
# Needs:        Windows PowerShell 5.1 and the SqlServer module (Install-Module SqlServer)
# Permissions:  VIEW ANY DATABASE and SELECT on msdb.dbo.backupset (sysadmin has both)
# Changes:      nothing on the servers; writes a CSV report on this PC
# Explanation:  https://www.solutionsgroupunlimited.com/guides/check-sql-server-backup-history-across-instances
# Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

param(
    [string[]]$ServerInstance = @('SQL01', 'SQL02', 'SQL03\SALES'),
    [int]$FullDays            = 8,      # newest full backup older than this: flagged
    [int]$DataHours           = 26,     # newest full OR differential older than this: flagged
    [int]$LogMinutes          = 60,     # FULL / BULK_LOGGED databases: newest log backup older than this: flagged
    [switch]$All,                       # list every database, not only the flagged ones
    [switch]$TrustServerCertificate,    # only for servers without a trusted certificate
    [string]$CsvPath          = "$env:USERPROFILE\Desktop\BackupStatus.csv"
)
Import-Module SqlServer -ErrorAction Stop

$query = @"
SET NOCOUNT ON;
SELECT  d.name AS database_name, d.recovery_model_desc AS recovery_model, d.state_desc AS state,
        b.last_full, b.last_diff, b.last_log, GETDATE() AS server_now
FROM sys.databases AS d
OUTER APPLY (
    SELECT MAX(CASE WHEN bs.type = 'D' THEN bs.backup_finish_date END) AS last_full,
           MAX(CASE WHEN bs.type = 'I' THEN bs.backup_finish_date END) AS last_diff,
           MAX(CASE WHEN bs.type = 'L' THEN bs.backup_finish_date END) AS last_log
    FROM msdb.dbo.backupset AS bs
    WHERE bs.database_name = d.name
) AS b
WHERE d.name <> N'tempdb' AND d.source_database_id IS NULL;
"@

function Get-Date2($v) { if ($v -is [DBNull] -or $null -eq $v) { $null } else { [datetime]$v } }

$found  = [System.Collections.Generic.List[object]]::new()
$failed = [System.Collections.Generic.List[object]]::new()

$sqlArgs = @{ Database = 'master'; Query = $query; QueryTimeout = 120; ErrorAction = 'Stop' }
if ($TrustServerCertificate) { $sqlArgs.TrustServerCertificate = $true }

foreach ($instance in $ServerInstance) {
    try {
        $rows = Invoke-Sqlcmd -ServerInstance $instance @sqlArgs
    }
    catch {
        $failed.Add([pscustomobject]@{ Instance = $instance; Error = $_.Exception.Message })
        continue
    }
    foreach ($r in $rows) {
        $now  = [datetime]$r.server_now           # the server's clock, so no time zone mix-ups
        $full = Get-Date2 $r.last_full
        $diff = Get-Date2 $r.last_diff
        $log  = Get-Date2 $r.last_log
        $data = @($full, $diff) | Where-Object { $_ } | Sort-Object -Descending | Select-Object -First 1

        $problems = @()
        if ($r.state -ne 'ONLINE') { $problems += "state $($r.state)" }
        elseif (-not $full) { $problems += 'no full backup recorded' }
        else {
            if ($full -lt $now.AddDays(-$FullDays))    { $problems += "full older than $FullDays days" }
            if ($data -lt $now.AddHours(-$DataHours))  { $problems += "no full or differential in $DataHours hours" }
            if ($r.recovery_model -ne 'SIMPLE' -and $r.database_name -ne 'model') {
                if (-not $log) { $problems += 'no log backup recorded' }
                elseif ($log -lt $now.AddMinutes(-$LogMinutes)) { $problems += "log older than $LogMinutes minutes" }
            }
        }
        if ($All -or $problems) {
            $found.Add([pscustomobject]@{
                Instance  = $instance
                Database  = $r.database_name
                Recovery  = $r.recovery_model
                LastFull  = $full
                LastDiff  = $diff
                LastLog   = $log
                Problem   = $problems -join '; '
            })
        }
    }
}

$sorted = $found | Sort-Object Instance, Database
$sorted | Format-Table Instance, Database, Recovery, LastFull, LastDiff, LastLog, Problem -AutoSize
$sorted | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8
"{0} databases listed from {1} instances, written to {2}" -f $found.Count, ($ServerInstance.Count - $failed.Count), $CsvPath

foreach ($f in $failed) { Write-Warning "$($f.Instance): $($f.Error)" }
