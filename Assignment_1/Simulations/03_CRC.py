import random
import sys
import time

# Fix non-verbose arguments


def terminate():
    print("Thank You For Using CRC Simulation...")
    time.sleep(2)
    sys.exit()


def menu():
    # divisor = [16, 15, 2, 0]     # CRC-16
    # divisor = [10, 9, 5, 1, 0]  # CRC-10
    divisor = [3, 1, 0]
    dividend = [15, 13, 11, 7, 4, 1, 0]

    print("Welcome to CRC simulation...\nChoose any of the following")
    print("[1]. Verbose Encoding-Decoding, Manual CRC Remainder Calculation.")
    print("[2]. Non-Verbose Bulk Error Detection Test By Enforcing Bit Flip.")
    print("[3]. Exit.")

    choice = int(input(">_ ").strip())

    if choice == 1:
        return verbose_test(divisor, dividend)

    elif choice == 2:
        print("[1]. Single Bit Error.\n[2]. Burst Error.\n[3]. Exit.")
        choice = int(input(">_ ").strip())
        if choice == 3:
            terminate()

        test_cnt = 1
        while test_cnt < 1000001:
            err_caught = 0
            mode = "Single Bit Error" if choice == 1 else "Burst Error"
            deg_dsor, _ = sort_n_get_deg(divisor)
            shifted_dividend = left_shift(dividend, shift_by=deg_dsor)
            remainder = division(divisor, shifted_dividend, verbose=False)
            code_word = encode(shifted_dividend, remainder)

            for i in range(test_cnt):
                error_induced = error_induction(code_word, divisor, choice, False)
                if decode(error_induced, divisor):
                    err_caught += 1
            rate = 100 * err_caught / test_cnt
            print(f"On {test_cnt} {mode} Test Run,")
            print(f"Caught Error {rate}%")
            test_cnt *= 100

        terminate()

    elif choice == 3:
        terminate()

    else:
        print("Invalid Choice...Retry...")
        return menu()


def error_induction(
    code_word: list[int], divisor: list[int], mode: int, verbose=False
) -> list[int]:

    error = []
    if verbose:
        print("Inducing error for test.")

    if mode == 1:  # single-bit
        idx = random.randint(0, code_word[0])
        error = [idx]

    elif mode == 2:  # burst
        left = random.randint(0, code_word[0])
        right = random.randint(0, code_word[0])
        while right == left:
            right = random.randint(0, code_word[0])
        if left > right:
            left, right = right, left

        if verbose:
            print(f"Burst Length: {right-left+1}")
            print(f"Exponents are: from {left} to {right}")

        error = list(range(left, right + 1))

    error = xor(code_word, error)
    _, error_induced = sort_n_get_deg(error)

    return error_induced


def sort_n_get_deg(lst: list[int]) -> tuple[int, list[int]]:
    if not lst:
        return -1, []
    sorted_lst = sorted(lst, reverse=True)
    degree = sorted_lst[0]
    return degree, sorted_lst


def left_shift(div: list[int], shift_by: int = -1) -> list[int]:
    degree, sorted_div = sort_n_get_deg(div)
    if degree < 0:
        return []
    if shift_by == -1:
        shift_by = degree
    return [val + shift_by for val in sorted_div]


def xor(a: list[int], b: list[int]) -> list[int]:
    common = set(a) & set(b)
    res = [x for x in a if x not in common]
    res.extend(y for y in b if y not in common)
    return res


def show_poly(lst: list[int]) -> str:
    if not lst:
        return "0"
    tmp = [f"x^{exp}" for exp in lst if exp]
    if lst[-1] == 0:
        tmp.append("1")

    return " + ".join(tmp)


def division(divisor: list[int], dividend: list[int], verbose=False) -> list[int]:
    deg_dsor, divisor = sort_n_get_deg(divisor)
    if deg_dsor < 0:
        raise ValueError("Divisor cannot be empty")

    remainder = dividend[:]
    while True:
        deg_div, remainder = sort_n_get_deg(remainder)
        if deg_div < deg_dsor:
            break

        diff = deg_div - deg_dsor
        shifted_divisor = left_shift(divisor, diff)
        if verbose:
            print(
                f"({show_poly(remainder)}) MOD ({show_poly(shifted_divisor)}) = ",
                end="",
            )

        remainder = xor(remainder, shifted_divisor)
        if verbose:
            print(f"({show_poly(remainder)})\n")

    return remainder


def encode(shifted_dataword: list[int], remainder: list[int]) -> list[int]:
    return xor(shifted_dataword, remainder)


def decode(code_word: list[int], divisor: list[int]) -> list[int]:
    return division(divisor, code_word)


def verbose_test(divisor: list[int], dividend: list[int], verbose=True) -> None:
    deg_dsor, _ = sort_n_get_deg(divisor)

    print("\nFor encoding CRC,")
    print(f"Divide the dataword shifted by divisor degree ({deg_dsor}) by divisor.")
    print(f"Dataword: {show_poly(dividend)}\nDivisor : {show_poly(divisor)}")

    shifted_dividend = left_shift(dividend, shift_by=deg_dsor)
    if verbose:
        print(f"Shifted Dataword: {show_poly(shifted_dividend)}\n")

    remainder = division(divisor, shifted_dividend, verbose)
    print(f"CRC Remainder: {show_poly(remainder)}")

    code_word = encode(shifted_dividend, remainder)
    print(f"Transmitted Codeword: {show_poly(code_word)}\n")

    # code_word = error_induction(code_word)

    print(f"On receiver end\nDecoding...\n")
    rem_dec = decode(code_word, divisor)
    print(f"Remainder: {show_poly(rem_dec)}")

    if rem_dec:
        print("Non zero remainder indicates error in transmission")
    else:
        print("Zero remainder indicates no error in intransmisison")

    terminate()


if __name__ == "__main__":
    menu()
