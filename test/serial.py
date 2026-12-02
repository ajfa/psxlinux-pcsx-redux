#!/usr/bin/env python3
"""Connect to PCSX-Redux's SIO1 TCP server, record what the PlayStation sends and type text at
given times. Usage: serial.py <port> <seconds> <output> ["sec:text" ...]  (\\r = Enter)"""
import socket, sys, time

port, secs, out = int(sys.argv[1]), float(sys.argv[2]), sys.argv[3]
pending = [(float(a.split(':', 1)[0]), a.split(':', 1)[1]) for a in sys.argv[4:]]
t0 = time.time()
s = None
while time.time() - t0 < 30 and s is None:
    try:
        s = socket.create_connection(('127.0.0.1', port), timeout=1)
    except OSError:
        time.sleep(0.3)
if s is None:
    sys.exit('no connection')
s.settimeout(0.2)
buf = b''
while time.time() - t0 < secs:
    try:
        d = s.recv(4096)
        if not d:
            break
        buf += d
    except socket.timeout:
        pass
    while pending and pending[0][0] <= time.time() - t0:
        for c in pending.pop(0)[1].replace('\\r', '\r').encode('latin1'):
            s.sendall(bytes([c]))
            time.sleep(0.05)
open(out, 'wb').write(buf)
print(len(buf), 'bytes')
