import socket
import random
import time

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind(("localhost", 5000))

expected = 0
message = []  # collected frames
print("Receiver is listening on localhost port 5000\nAwaiting frames...")

cases = ['Normal Transmission', 'Frame Lost/Corrupted', 'ACK Lost', 'ACK Delayed']

while True:
    data, addr = sock.recvfrom(1024)
    seq, frame = data.decode().strip().split('-', 1)
    seq = int(seq)
    rand = random.randint(0, 3)
    print(f"\n[{cases[rand]}]")

    if rand == 1:
        print(f"Frame {seq} lost")
        continue

    if seq == expected:
        print(f"Received frame {seq}-{frame}")
        expected = 1 - expected
        if frame != 'DISC':
            message.append(frame)  # only new frames, never duplicates
    else:
        print(f"Duplicate frame {seq}-{frame}, discarded")

    ack = 1 - seq

    if rand == 2:
        print(f"ACK {ack} lost")
        continue

    if rand == 3:
        print("Delaying ACK...")
        time.sleep(3)

    sock.sendto(str(ack).encode(), addr)
    print(f"Sent ACK {ack}")

    if frame == 'DISC':
        break

print("\nFull message received:", ' '.join(message))
sock.close()