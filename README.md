# SQL Server and Windows admin scripts

Small PowerShell and T-SQL scripts for the jobs a DBA or sysadmin does across several servers:
compare logins and Agent jobs, check backup history, search logs, find services that did not start.

Each script has a header that says what it needs and what it was tested on.
Each one has a longer explanation on our site, linked below.

## Before you run anything
- Read the script first.
- The scripts in this repository only read and report, unless the header says otherwise.
- Try it on a test server. Your versions, permissions and naming may differ from ours.
- Some scripts print password hashes or account names. Treat that output like a password file.

## Scripts
| Script | What it answers | Explanation |
|---|---|---|
| sql-server/logins/compare-logins.ps1 | Do two servers have the same logins, SIDs and passwords? | [guide](https://www.solutionsgroupunlimited.com/guides/transfer-sql-server-logins-sid-password) |
| sql-server/logins/script-server-roles-and-permissions.sql | Which server roles and permissions will a login copy miss? | |
| sql-server/jobs/find-agent-job-failures.ps1 | Which Agent jobs failed, on any of my servers? | [guide](https://www.solutionsgroupunlimited.com/guides/check-sql-server-agent-job-failures-across-servers) |
| sql-server/jobs/compare-agent-jobs.ps1 | Are the jobs the same on both servers? | [guide](https://www.solutionsgroupunlimited.com/guides/compare-sql-agent-jobs-between-servers) |
| sql-server/backups/check-backup-history.ps1 | Which databases lack a recent backup? | [guide](https://www.solutionsgroupunlimited.com/guides/check-sql-server-backup-history-across-instances) |
| sql-server/config/compare-linked-servers.ps1 | Which linked servers differ? | [guide](https://www.solutionsgroupunlimited.com/guides/compare-linked-servers-between-sql-servers) |
| sql-server/config/compare-trace-flags.ps1 | Which trace flags differ, now and at startup? | [guide](https://www.solutionsgroupunlimited.com/guides/compare-trace-flags-between-sql-server-instances) |
| sql-server/logs/search-error-logs.ps1 | What do the error logs of all my instances say? | [guide](https://www.solutionsgroupunlimited.com/guides/read-sql-server-error-logs-from-multiple-instances) |
| sql-server/security/find-failed-logins.ps1 | Who is failing to sign in (error 18456)? | [guide](https://www.solutionsgroupunlimited.com/guides/find-failed-sql-server-logins-error-18456) |
| windows/services/find-service-start-failures.ps1 | Which services failed to start, and why? | [guide](https://www.solutionsgroupunlimited.com/guides/windows-service-failed-to-start-event-7000) |
| windows/logs/search-event-logs.ps1 | Search Event Logs on several servers | [guide](https://www.solutionsgroupunlimited.com/guides/search-event-logs-on-multiple-servers) |
| git/find-unpushed-commits.ps1 | Which repositories hold work that is only on this PC? | [guide](https://www.solutionsgroupunlimited.com/guides/find-unpushed-git-commits-in-all-repos) |

Some scripts read a `.sql` file that sits in the same folder, so download the folder, not one file.

## Questions and fixes
Open an issue. Say which script, which SQL Server and Windows version, and what you saw.
Remove server names, account names and hashes before you paste output.

## Who we are
Solutions Group Unlimited makes Windows and SQL Server tools and does remote DBA work.
The scripts are free and work without any of our products.

## License
MIT. No warranty.
