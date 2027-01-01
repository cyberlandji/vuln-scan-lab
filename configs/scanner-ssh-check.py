"""Checks whether the scanner's SSH library can connect to the target (no login).

Run on the scanner, from the Greenbone compose folder:
    sudo docker compose exec -T ospd-openvas python3 - < scanner-ssh-check.py
"""
import ctypes as c

s = c.CDLL("libssh.so.4")
s.ssh_new.restype = c.c_void_p
s.ssh_get_error.restype = c.c_char_p
p = c.c_void_p(s.ssh_new())
s.ssh_options_set(p, 0, b"192.168.77.129")  # option 0 = host
print("CONNECT OK" if s.ssh_connect(p) == 0 else s.ssh_get_error(p).decode())
