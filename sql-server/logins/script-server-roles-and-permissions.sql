-- What it does: prints the statements for user-defined server roles, their members and server permissions, which sp_help_revlogin leaves out.
-- Needs:        SQL Server (run on the source instance)
-- Permissions:  sysadmin
-- Changes:      nothing; it only prints statements for you to review
-- Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
-- Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

USE [master];
SET NOCOUNT ON;
-- Prints the statements that sp_help_revlogin leaves out. It changes nothing.

-- 1. User-defined server roles
SELECT 'IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE type = ''R'' AND name = N'''
       + REPLACE(name, '''', '''''') + ''') CREATE SERVER ROLE ' + QUOTENAME(name) + ';' AS statement_to_review
FROM sys.server_principals
WHERE type = 'R'
  AND is_fixed_role = 0
  AND name <> 'public'
  AND name NOT LIKE '##%'
ORDER BY name;

-- 2. Members of user-defined roles (and of the ##MS_ roles added in SQL Server 2022)
SELECT 'ALTER SERVER ROLE ' + QUOTENAME(r.name) + ' ADD MEMBER ' + QUOTENAME(m.name) + ';' AS statement_to_review
FROM sys.server_role_members AS rm
JOIN sys.server_principals AS r ON r.principal_id = rm.role_principal_id
JOIN sys.server_principals AS m ON m.principal_id = rm.member_principal_id
WHERE (r.is_fixed_role = 0 OR r.name LIKE '##%')
  AND m.name NOT LIKE '##%'
  AND m.name NOT LIKE 'NT SERVICE\%'
  AND m.name NOT LIKE 'NT AUTHORITY\%'
  AND m.name <> 'sa'
ORDER BY r.name, m.name;

-- 3. Server-level permissions of logins and user-defined roles
SELECT CASE WHEN sp.state = 'W' THEN 'GRANT' ELSE sp.state_desc END COLLATE DATABASE_DEFAULT
       + ' ' + sp.permission_name COLLATE DATABASE_DEFAULT + ' TO ' + QUOTENAME(p.name)
       + CASE WHEN sp.state = 'W' THEN ' WITH GRANT OPTION' ELSE '' END + ';' AS statement_to_review
FROM sys.server_permissions AS sp
JOIN sys.server_principals AS p ON p.principal_id = sp.grantee_principal_id
WHERE sp.class = 100
  AND p.type IN ('S', 'U', 'G', 'R')
  AND p.name <> 'public'
  AND p.name <> 'sa'
  AND p.name NOT LIKE '##%'
  AND p.name NOT LIKE 'NT SERVICE\%'
  AND p.name NOT LIKE 'NT AUTHORITY\%'
  AND NOT (sp.permission_name = 'CONNECT SQL' AND sp.state = 'G')
ORDER BY p.name, sp.permission_name;
