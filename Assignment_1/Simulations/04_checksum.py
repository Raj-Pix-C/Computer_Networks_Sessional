import math
import random
import sys
import time


def error_induction(words: list[int], mode: int, m=8, verbose=False) -> list[int]:
    if not words or m <= 0:
        return words[:]

    max_val = (1 << m) - 1
    corrupted = words[:]

    if verbose:
        print("Inducing error for test.")

    word_idx = random.randint(0, len(corrupted) - 1)

    if mode == 1:  # single-bit
        bit_pos = random.randint(0, m - 1)
        corrupted[word_idx] ^= 1 << bit_pos
        if verbose:
            print(f"Flipped bit {bit_pos} in word {word_idx}.")

    elif mode == 2:  # burst
        left = random.randint(0, m - 1)
        right = random.randint(0, m - 1)
        while right == left and m > 1:
            right = random.randint(0, m - 1)
        if left > right:
            left, right = right, left

        burst_mask = ((1 << (right - left + 1)) - 1) << left
        corrupted[word_idx] ^= burst_mask
        if verbose:
            print(f"Burst Length: {right - left + 1}")
            print(f"Bits flipped in word {word_idx}: {left} to {right}")

    corrupted[word_idx] &= max_val
    return corrupted


def ones_comp_helper(words: list[int], m=8) -> int:
    mod = (1 << m) - 1
    summ = sum(words) % mod
    if summ == 0 and any(word != 0 for word in words):
        summ = mod

    return summ


def str_to_int_list(msg: str, verbose=True) -> list[int]:
    res: int = []
    if verbose:
        print("Converting message to 8-bit ascii codes(chunks)")
    for char in msg:
        res.append(ord(char))
        if verbose:
            print(format(ord(char), "08b"), end=" ")
    if verbose:
        print()

    return res


def promt_n_encode_checksum(m=8, verbose=True) -> list[int]:
    print("Welcome to Checksum Simulation...\n")
    ip = input("Enter a long Sentence: ")
    words = str_to_int_list(ip, verbose=True)

    mod = (1 << m) - 1
    checksum = mod - ones_comp_helper(words, 8)
    words.append(checksum)
    if verbose:
        print(f"Checksum: {checksum}")

    return words


def decode(words: list[int], m=8) -> int:
    mod = (1 << m) - 1
    return mod - ones_comp_helper(words, 8)


def terminate():
    print("Thank You For Using CRC Simulation...")
    time.sleep(2)
    sys.exit()


def menu(verbose=False):
    ip = promt_n_encode_checksum()
    test_cnt = 1

    print("\n[1]. Single-Bit Error Test.\n[2]. Burst Error Test.")
    choice = int(input("[3]. Exit.\n>_ ").strip())

    if choice not in [1, 2, 3]:
        raise ValueError("Illegal Action.")
    elif choice == 3:
        sys.exit()

    test_cnt = 1

    while test_cnt < 1000001:
        err_caught = 0

        for i in range(test_cnt):
            corrupted = error_induction(ip, choice)
            dec_out = decode(corrupted)
            if dec_out:
                err_caught += 1
                if verbose:
                    print(f"Decoder output: {decout}\nNon-Zero indicates error.")
            else:
                if verbose:
                    print("Zero indicates no error.")

        rate = 100 * err_caught / test_cnt
        mode = "Single Bit Error" if choice == 1 else "Burst Error"
        print(f"On {test_cnt} {mode} Test Run,")
        print(f"Caught Error {rate}%")
        test_cnt *= 100

    terminate()


if __name__ == "__main__":
    menu()
