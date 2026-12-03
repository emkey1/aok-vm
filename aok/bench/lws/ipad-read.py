import socket,sys,time      # rd.py PORT FILE: the guest's lines until LWS-END; gives up after 600 s, or 120 s of silence
end=time.time()+600; s=socket.create_connection(('100.80.152.33',int(sys.argv[1])),10); s.settimeout(120); b=b''
try:
    while time.time()<end and b'LWS-END' not in b:
        d=s.recv(4096)
        if not d: break
        b+=d
except OSError as e: print('read:',e)
open(sys.argv[2],'wb').write(b)
