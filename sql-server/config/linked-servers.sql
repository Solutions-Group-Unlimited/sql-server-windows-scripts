-- What it does: one row per linked server, used by compare-linked-servers.ps1. provider_string can hold a password.
-- Needs:        SQL Server 2017 or later
-- Permissions:  sysadmin (a login with less may see fewer linked servers)
-- Changes:      nothing
-- Explanation:  https://www.solutionsgroupunlimited.com/guides/compare-linked-servers-between-sql-servers
-- Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
-- Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

USE [master];
SELECT s.name                                        AS linked_server,
       s.product, s.provider, s.data_source, s.location, s.catalog,
       s.provider_string,
       s.connect_timeout, s.query_timeout,
       s.is_data_access_enabled                      AS data_access,
       s.is_remote_login_enabled                     AS rpc,
       s.is_rpc_out_enabled                          AS rpc_out,
       s.is_collation_compatible                     AS collation_compatible,
       s.uses_remote_collation                       AS use_remote_collation,
       s.collation_name,
       s.lazy_schema_validation,
       s.is_remote_proc_transaction_promotion_enabled AS remote_proc_transaction_promotion,
       (SELECT STRING_AGG(CAST(CONCAT(
                   CASE WHEN ll.local_principal_id = 0 THEN N'(all other logins)' ELSE p.name END, N' -> ',
                   CASE WHEN ll.uses_self_credential = 1 THEN N'(self)'
                        ELSE ISNULL(ll.remote_name, N'(no login)') END) AS nvarchar(max)), N'; ')
               WITHIN GROUP (ORDER BY CASE WHEN ll.local_principal_id = 0 THEN N'' ELSE p.name END)
        FROM sys.linked_logins AS ll
        LEFT JOIN sys.server_principals AS p ON p.principal_id = ll.local_principal_id
        WHERE ll.server_id = s.server_id)            AS login_mappings,
       s.modify_date
FROM sys.servers AS s
WHERE s.is_linked = 1
ORDER BY s.name;
