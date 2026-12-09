

def bit_stuffing():
    return


def byte_stuffing():
    return


def bit_unstuffing():
    return


def byte_unstuffing():
    return


def prompt_user():
    mode = input('Simulate\n\n[1] Bit Stuffing & Unstuffing\n[2] Byte Stuffing & Unstuffing\n\nChoose Mode: ')
    msg = input('\nHi sender Node!\nmessage to send: ')
    return {
        'Mode': mode,
        'Message': msg
    }

def translate(msg: str) -> str:
    binary_str = ''

    for char in msg:
        ascii_8 = ord(char)
        tmp_bin = format(ascii_8, '08b')
        binary_str += tmp_bin
        print(f"{char}: {tmp_bin}")
    
    return binary_str


def main():
    ip = prompt_user()
    print(translate(ip['Message']))
    return


if __name__ == '__main__':
    main()