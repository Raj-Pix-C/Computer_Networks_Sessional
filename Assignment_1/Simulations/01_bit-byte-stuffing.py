import sys


def mid_report(d: dict) -> str:
    mode_of_op = "Bit Stuffing" if d['Mode'] == 1 else "Byte Stuffing"
    stuffed_payload = bit_stuffing(d) if d['Mode'] == 1 else byte_stuffing(d)
    sender_frame = d['Flag']+d['Address']+d['Control']+d['Protocol']
    tmp = stuffed_payload+d['FCS']+d['Flag']
    sender_frame += tmp

    print(f"\nStructure of a {d['Frame-Format']} frame is")
    print("  --------------------------------------------------------------  ")
    print("  | Flag | Address | Control | Protocol | Payload | FCS | Flag |  ")
    print("  --------------------------------------------------------------  ")
    print(f"Here,\nFlag: {d['Flag']}\nAddress: {d['Address']}")
    print(f"Control: {d['Control']}\nProtocol: {d['Protocol']}")
    print(f"Payload: {d['Payload']}\nFCS: {d['FCS']}")
    print(f"\nSelected Mode of Operation: [{d['Mode']}]. {mode_of_op}")
    print(f"Payload After {mode_of_op}: {stuffed_payload}")
    print(f"Sender Frame: {sender_frame}")
    print("------------------------------------------------------------------")

    return sender_frame


def strip_frame(frame: str, mode: int) -> str:
    flag, address, control, protocol = frame[:8], frame[8:16], frame[16:24], frame[24:40]
    fcs, end_flag, stuffed_payload = frame[-24:-8], frame[-8:], frame[40:-24]

    print(f"\nReceived Frame: {frame}\n")
    print(f"Here,\nFlag: {flag}\nAddress: {address}")
    print(f"Control: {control}\nProtocol: {protocol}\nFCS: {fcs}\n")

    head = f"{flag} {address} {control} {protocol} "
    print(f"Frame: {head}{stuffed_payload} {fcs} {end_flag}")
    print(f"Stuffed Payload: {stuffed_payload}")

    payload = bit_unstuffing(stuffed_payload) if mode == 1 else byte_unstuffing(stuffed_payload)
    print(f"\nPayload After Unstuffing: {payload}\n")

    chars = []
    for i in range(0, len(payload), 8):
        bits = payload[i:i+8]
        char = chr(int(bits, 2))
        print(f"{bits}: {char}")
        chars.append(char)

    message = ''.join(chars)
    print(f"\nReceived Message: {message}")
    return message


def bit_stuffing(d: dict) -> str:
    cnt: int = 0
    stuffed_payload = ''
    for bit in d['Payload']:
        if bit == '0':
            cnt = 0
        if bit == '1':
            cnt += 1
        stuffed_payload += bit
        if cnt == 5:
            stuffed_payload += '0'
            cnt = 0

    return stuffed_payload


def byte_stuffing(d: dict) -> str:
    payload = d['Payload']
    flag = d['Flag']
    esc_char1 = format(27, '08b')  # ESC
    print("this is "+esc_char1)
    esc_char2 = format(125, '08b')  # ESC according to Text Book
    stuffed_payload = ''
    for i in range(0, len(payload), 8):
        code = payload[i:i+8]
        if code == esc_char1 or code == esc_char2 or code == flag:
            stuffed_payload += esc_char1
        stuffed_payload += code

    return stuffed_payload


def bit_unstuffing(stuffed_payload: str) -> str:
    cnt: int = 0
    unstuffed_payload = ''
    i = 0
    while i < len(stuffed_payload):
        bit = stuffed_payload[i]
        if bit == '0':
            cnt = 0
        if bit == '1':
            cnt += 1
        if cnt == 5 and i+1 < len(stuffed_payload) and stuffed_payload[i+1] == '0':
            i += 1
            cnt = 0
        unstuffed_payload += bit
        i += 1

    return unstuffed_payload


def byte_unstuffing(stuffed_payload: str) -> str:
    esc_char1 = format(27, '08b')  # ESC
    unstuffed_payload = ''
    i = 0
    while i < len(stuffed_payload):
        code = stuffed_payload[i:i+8]
        if code == esc_char1:
            i += 8  # drop ESC, keep the next byte as data
            code = stuffed_payload[i:i+8]
        unstuffed_payload += code
        i += 8

    return unstuffed_payload


def prompt_user() -> dict:
    print('Simulate\n\n[1] Bit Stuffing & Unstuffing')
    print('[2] Byte Stuffing & Unstuffing')
    print('[q] Exit Simulation')
    print('\nChoose Mode: ', end="")

    mode = input().strip()
    if mode == 'q':
        sys.exit()

    if mode != '1' and mode != '2':
        print("Input Valid Options only!")
        return prompt_user()
    mode = int(mode)

    msg = input('\nHi sender Node!\nmessage to send: ')
    return {
        'Mode': mode,
        'Message': msg
    }


def translate(d: dict) -> dict:
    binary_str = ''

    for char in d['Message']:
        ascii_8 = ord(char)
        tmp_bin = format(ascii_8, '08b')
        binary_str += tmp_bin
        print(f"{char}: {tmp_bin}")

    return {
        'Flag': '01111110',
        'Address': '11111111',
        'Control': '00000011',
        'Protocol': '0000000000100001', # 0x0021 (IPv4)
        'Payload': binary_str,
        'FCS': '1111000011110000',
        'Mode': d['Mode'],
        'Frame-Format': 'PPP'
    }


def main():
    user_input = prompt_user()
    frame_dict = translate(user_input)

    # Sender side
    sender_frame = mid_report(frame_dict)

    # Receiver side
    print("--------------------------------------------------------------")
    strip_frame(sender_frame, frame_dict['Mode'])


if __name__ == '__main__':
    main()