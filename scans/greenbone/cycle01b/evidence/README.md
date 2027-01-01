# Evidence index: cycle 01b

Screenshots are cropped to the terminal or console window. Text files are raw output saved on the scanner. Real time is CET; the clock of msf2 is about 11 h 46 min slow and uses US Eastern time.

| # | Topic | Files | Proves |
|---|---|---|---|
| 09 | Tomcat during scan 04 | `09-tomcat-monitor-unauth.txt` | Tomcat answered during the whole scan |
| 10 | Tomcat during scan 05 | `10-tomcat-monitor-auth-failed.txt` · `10-tomcat-outofmemory.png` · `10-tomcat-monitor-auth.txt` | first run: hang after an `OutOfMemoryError` · second run: stable |
| 11 | Scanner SSH problem | `11-ssh-kex-error-before.png` · `11-ssh-connect-ok-after.png` | the scanner could not open SSH to msf2, then could |
| 12 | Authenticated scan 05 | `12-auth-log-gvmscan-accepted.png` | Greenbone really logged in as `gvmscan` |
| 13 | `/dav/` before | `13-dav-put-before.txt` · `13-dav-get-before.txt` · `13-dav-php-executes-before.png` | upload without login, uploaded PHP executed (`42`) |
| 14 | `/dav/`, AJP, weak accounts after | `14-dav-config-after.png` · `14-fixes-after.txt` · `14-fixes-verify-after.png` · `14-user-login-denied-after.png` | upload refused, 8009 closed, `user` login denied, DVWA and Tomcat still work |
| 15 | Other services before | `15-quickwins-before.png` | dRuby, r-services, Telnet, TFTP, PostgreSQL reachable |
| 16 | Other services after | `16-druby-inetd-config-after.png` · `16-postgresql-config-after.png` · `16-quickwins-after.txt` · `16-quickwins-after.png` | ports closed, PostgreSQL still works locally |
| 17 | SSH restriction | `17-ssh-allowusers-after.png` · `17-ssh-allowusers-log.png` | `msfadmin` refused by the rule, `gvmscan` accepted |
| 18 | Reboot test | `18-post-reboot.txt` · `18-post-reboot.png` | all fixes persist |
| 19 | Verification scan 07 | `19-auth-log-verify-scan.png` · `19-tomcat-monitor-verify.txt` · `19-tomcat-hang-timeline.png` · `19-tomcat-stopped-syslog.png` | login worked, Tomcat hung at 22:49 and was stopped by hand |
