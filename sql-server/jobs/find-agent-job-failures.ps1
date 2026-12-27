# What it does: lists failed and canceled SQL Server Agent jobs across several instances.
# Needs:        Windows PowerShell 5.1 and the SqlServer module (Install-Module SqlServer)
# Permissions:  sysadmin, or SELECT on msdb.dbo.sysjobs and sysjobhistory
# Changes:      nothing on the servers; writes a CSV report on this PC
# Explanation:  https://www.solutionsgroupunlimited.com/guides/check-sql-server-agent-job-failures-across-servers
# Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

param(
    [string[]]$ServerInstance = @('SQL01', 'SQL02', 'SQL03\SALES'),
    [int]$Hours               = 24,                 # how far back to look
    [switch]$IncludeSteps,                          # also list the failed steps, not only the job outcome
    [switch]$TrustServerCertificate,                # only for servers without a trusted certificate
    [string]$CsvPath          = "$env:USERPROFILE\Desktop\AgentJobFailures.csv"
)
Import-Module SqlServer -ErrorAction Stop

$stepFilter = if ($IncludeSteps) { '' } else { 'AND h.step_id = 0' }
$query = @"
SET NOCOUNT ON;
DECLARE @Since datetime = DATEADD(HOUR, -$Hours, GETDATE());
SELECT  j.name AS job_name, h.step_id, h.step_name, x.start_time,
        x.duration_s, h.run_status, h.sql_message_id, h.sql_severity, h.message
FROM msdb.dbo.sysjobhistory AS h
JOIN msdb.dbo.sysjobs AS j ON j.job_id = h.job_id
CROSS APPLY (SELECT DATETIMEFROMPARTS(h.run_date / 10000, h.run_date % 10000 / 100, h.run_date % 100,
                    h.run_time / 10000, h.run_time % 10000 / 100, h.run_time % 100, 0) AS start_time,
                    (h.run_duration / 10000) * 3600 + (h.run_duration % 10000 / 100) * 60
                    + h.run_duration % 100 AS duration_s) AS x
WHERE h.run_status IN (0, 3)
  AND h.run_date >= CONVERT(int, CONVERT(char(8), @Since, 112))
  AND x.start_time >= @Since
  $stepFilter;
"@

$outcome = @{ 0 = 'Failed'; 3 = 'Canceled' }
$found   = [System.Collections.Generic.List[object]]::new()
$failed  = [System.Collections.Generic.List[object]]::new()

$sqlArgs = @{ Database = 'msdb'; Query = $query; QueryTimeout = 120; ErrorAction = 'Stop' }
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
        $found.Add([pscustomobject]@{
            Started  = $r.start_time
            Instance = $instance
            Job      = $r.job_name
            Step     = if ($r.step_id -eq 0) { '(job outcome)' } else { "$($r.step_id) $($r.step_name)" }
            Outcome  = $outcome[[int]$r.run_status]
            Seconds  = $r.duration_s
            Error    = if ($r.sql_message_id -gt 0) { $r.sql_message_id } else { $null }
            Message  = $r.message
        })
    }
}

$sorted = $found | Sort-Object Started -Descending
$sorted | Format-Table Started, Instance, Job, Step, Outcome, Error -AutoSize
$sorted | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8
"{0} failed or canceled runs on {1} instances in the last {2} hours, written to {3}" -f `
    $found.Count, $ServerInstance.Count, $Hours, $CsvPath

foreach ($f in $failed) { Write-Warning "$($f.Instance): $($f.Error)" }
