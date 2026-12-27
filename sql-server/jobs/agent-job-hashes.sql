-- What it does: one hash row per Agent job, used by compare-agent-jobs.ps1.
-- Needs:        SQL Server 2017 or later
-- Permissions:  sysadmin, or SELECT on the msdb job tables
-- Changes:      nothing
-- Explanation:  https://www.solutionsgroupunlimited.com/guides/compare-sql-agent-jobs-between-servers
-- Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
-- Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

USE [msdb];
WITH steps AS (
    SELECT s.job_id,
           STRING_AGG(CAST(CONCAT(s.step_id, N'|', s.step_name, N'|', s.subsystem, N'|', s.database_name, N'|',
                                  s.database_user_name, N'|', s.on_success_action, N'|', s.on_success_step_id, N'|',
                                  s.on_fail_action, N'|', s.on_fail_step_id, N'|', s.retry_attempts, N'|',
                                  s.retry_interval, N'|', s.output_file_name, N'|', px.name, N'|', s.command)
                       AS nvarchar(max)), N'#') WITHIN GROUP (ORDER BY s.step_id) AS txt
    FROM dbo.sysjobsteps AS s
    LEFT JOIN dbo.sysproxies AS px ON px.proxy_id = s.proxy_id
    GROUP BY s.job_id
), schedules AS (
    SELECT js.job_id,
           STRING_AGG(CAST(CONCAT(sc.name, N'|', sc.enabled, N'|', sc.freq_type, N'|', sc.freq_interval, N'|',
                                  sc.freq_subday_type, N'|', sc.freq_subday_interval, N'|', sc.freq_relative_interval, N'|',
                                  sc.freq_recurrence_factor, N'|', sc.active_start_date, N'|', sc.active_end_date, N'|',
                                  sc.active_start_time, N'|', sc.active_end_time)
                       AS nvarchar(max)), N'#') WITHIN GROUP (ORDER BY sc.name) AS txt
    FROM dbo.sysjobschedules AS js
    JOIN dbo.sysschedules AS sc ON sc.schedule_id = js.schedule_id
    GROUP BY js.job_id
)
SELECT j.name AS job_name,
       CONVERT(char(64), HASHBYTES('SHA2_256',
           CONCAT(N'', j.enabled, N'|', j.description, N'|', c.name, N'|', SUSER_SNAME(j.owner_sid), N'|',
                  j.start_step_id, N'|', j.notify_level_email, N'|', o.name, N'|', j.notify_level_eventlog, N'|',
                  j.delete_level)), 2)                                   AS header_hash,
       CONVERT(char(64), HASHBYTES('SHA2_256', ISNULL(st.txt, N'')), 2) AS steps_hash,
       CONVERT(char(64), HASHBYTES('SHA2_256', ISNULL(sh.txt, N'')), 2) AS schedules_hash
FROM dbo.sysjobs AS j
JOIN dbo.syscategories AS c ON c.category_id = j.category_id
LEFT JOIN dbo.sysoperators AS o ON o.id = j.notify_email_operator_id
LEFT JOIN steps AS st ON st.job_id = j.job_id
LEFT JOIN schedules AS sh ON sh.job_id = j.job_id
ORDER BY j.name;
