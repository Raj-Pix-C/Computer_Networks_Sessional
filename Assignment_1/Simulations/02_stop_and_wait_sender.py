import socket

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.settimeout(2)

frames = ['Hi', 'This', 'Is', 'The', 'Sender', 'DISC']
seq = 0

for frame in frames:
    while True:
        tmp = f"{seq}-{frame}"
        sock.sendto(tmp.encode(), ("localhost", 5000))
        print(f"Sent frame: {tmp}")

        try:
            ack, _ = sock.recvfrom(1024)
            print(f"Received ACK: {ack.decode()}\n")
            break
        except socket.timeout:
            print("ACK not received! Resending...\n")
    seq = 1 - seq

print("All frames sent successfully...Terminating.")