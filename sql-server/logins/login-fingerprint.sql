-- What it does: one row per login, used by compare-logins.ps1. The output contains password fingerprints: treat it like a password file.
-- Needs:        SQL Server
-- Permissions:  sysadmin
-- Changes:      nothing
-- Explanation:  https://www.solutionsgroupunlimited.com/guides/transfer-sql-server-logins-sid-password
-- Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
-- Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

USE [master];
SET QUOTED_IDENTIFIER ON;  -- sqlcmd defaults to OFF; the FOR XML ... .value() calls need ON
SELECT p.name,
       p.type_desc,
       CONVERT(varchar(200), p.sid, 1) AS sid,
       CONVERT(varchar(66), HASHBYTES('SHA2_256', l.password_hash), 1) AS password_fingerprint,
       p.is_disabled,
       p.default_database_name,
       l.is_policy_checked,
       l.is_expiration_checked,
       ISNULL(STUFF((SELECT ', ' + r.name
                     FROM sys.server_role_members AS rm
                     JOIN sys.server_principals AS r ON r.principal_id = rm.role_principal_id
                     WHERE rm.member_principal_id = p.principal_id
                     ORDER BY r.name
                     FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, ''), '') AS server_roles,
       ISNULL(STUFF((SELECT ', ' + sp.state_desc + ' ' + sp.permission_name
                     FROM sys.server_permissions AS sp
                     WHERE sp.grantee_principal_id = p.principal_id
                       AND NOT (sp.permission_name = 'CONNECT SQL' AND sp.state = 'G')
                     ORDER BY sp.permission_name
                     FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, ''), '') AS server_permissions
FROM sys.server_principals AS p
LEFT JOIN sys.sql_logins AS l ON l.principal_id = p.principal_id
WHERE p.type IN ('S', 'U', 'G')
  AND p.name NOT LIKE '##%'
  AND p.name NOT LIKE 'NT SERVICE\%'
  AND p.name NOT LIKE 'NT AUTHORITY\%'
  AND p.name <> 'sa'
ORDER BY p.name;
