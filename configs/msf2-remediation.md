# msf2 remediation — exact changes (cycle 01)

Target: Metasploitable 2 (Ubuntu 8.04, EOL — no package updates possible). Every change was verified twice: vulnerability check fails **and** the service that should keep running still works. Evidence: [`scans/greenbone/cycle01/evidence/`](../scans/greenbone/cycle01/evidence/).

## 1. vsftpd 2.3.4 backdoor (21, 6200) — CVE-2011-2523

`/etc/xinetd.d/vsftpd`
```diff
-        disable         = no
+        disable         = yes
```
```bash
sudo /etc/init.d/xinetd restart
```

## 2. DistCC (3632) — CVE-2004-2687

`/etc/default/distcc`
```diff
-STARTDISTCC="true"
+STARTDISTCC="false"
```
Not enough: the init script ignores the setting (`stop` → "not implemented", `restart` → "hah!").
```bash
sudo kill <distccd PID>
sudo update-rc.d -f distcc remove     # remove boot links
sudo chmod -x /etc/init.d/distcc      # second safeguard
```

## 3. Ingreslock root shell (1524) — no CVE

`/etc/inetd.conf` (read by xinetd in inetd-compatibility mode)
```diff
-ingreslock stream tcp nowait root /bin/bash bash -i
+#ingreslock stream tcp nowait root /bin/bash bash -i
```
```bash
sudo /etc/init.d/xinetd restart
```

## 4. Tomcat Manager default credentials (8180)

`/etc/tomcat5.5/tomcat-users.xml` — all `<user>` entries removed (no admin use case on this host). Keep the closing tag — deleting it left malformed XML and hung Tomcat.
```xml
<?xml version='1.0' encoding='utf-8'?>
<tomcat-users>
  <role rolename="admin"/>
  <role rolename="tomcat"/>
  <role rolename="manager"/>
  <role rolename="role1"/>
</tomcat-users>
```
```bash
sudo /etc/init.d/tomcat5.5 restart
```

## 5. PHP-CGI argument injection (80) — CVE-2012-1823 (CISA KEV) — mitigation

`php-cgi` is Apache's handler for every `.php` file (`/etc/apache2/mods-enabled/php.conf`: `Action php5-cgi /cgi-bin/php`), so it cannot be removed. PHP's official workaround, added inside the `<VirtualHost>` of `/etc/apache2/sites-enabled/000-default` (rewrite rules in the global config are not inherited by virtual hosts):
```apache
    # CVE-2012-1823 mitigation: block php-cgi argument injection
    RewriteEngine on
    RewriteCond %{QUERY_STRING} ^[^=]*$
    RewriteCond %{QUERY_STRING} %2d|\- [NC]
    RewriteRule .? - [F,L]
```
```bash
sudo cp /etc/apache2/sites-enabled/000-default /root/000-default.bak   # rollback copy
sudo apache2ctl configtest        # reload only on "Syntax OK"
sudo /etc/init.d/apache2 reload
```
Residual risk: vulnerable PHP 5.2.4 stays installed — any vhost or config without this rule reopens the hole.

---

# Cycle 01b (2027-01-01)

Evidence: [`scans/greenbone/cycle01b/evidence/`](../scans/greenbone/cycle01b/evidence/). Every config file was backed up first, and all changes survived a reboot.

## 6. WebDAV upload without login (80, `/dav/`), no CVE

`/etc/apache2/sites-available/default`, line 64
```diff
-        DAV On
+        DAV Off
```
```bash
sudo apache2ctl configtest && sudo /etc/init.d/apache2 reload
```

## 7. Tomcat AJP connector (8009), CVE-2020-1938 "Ghostcat" (CISA KEV)

`/etc/tomcat5.5/server.xml`, lines 105-106. Apache does not use AJP on this host.
```diff
-    <Connector port="8009"
-               enableLookups="false" redirectPort="8443" protocol="AJP/1.3" />
+<!--     <Connector port="8009"
+               enableLookups="false" redirectPort="8443" protocol="AJP/1.3" /> -->
```
The XML was checked before the restart, because malformed XML hung Tomcat in cycle 01.

## 8. Weak accounts

```bash
sudo passwd -l user
sudo passwd -l service
```

## 9. dRuby (8787), no CVE, ran as root

`/etc/rc.local`, line 19
```diff
-nohup /usr/sbin/druby_timeserver.rb &
+#nohup /usr/sbin/druby_timeserver.rb &
```
```bash
sudo pkill -f druby_timeserver
```

## 10. r-services (512-514), Telnet (23), TFTP (69/udp)

`/etc/inetd.conf`, lines 2 and 4-7 commented out (`telnet`, `tftp`, `shell`, `login`, `exec`).
```bash
sudo /etc/init.d/xinetd restart
```

## 11. PostgreSQL default password (5432)

`/etc/postgresql/8.3/main/postgresql.conf`, line 56
```diff
-listen_addresses = '*'
+listen_addresses = 'localhost'
```
The password of `postgres` was replaced with a random one. Local administration still works through `ident`.

## 12. SSH access (22)

`/etc/ssh/sshd_config`
```diff
-PermitRootLogin yes
+PermitRootLogin no
+AllowUsers gvmscan@192.168.77.10
```
Only the scan account can log in, and only from the scanner. Checked with `sshd -t` before the reload, with a second session kept open.
