import random


def error_induction(code_word: list[int]) -> list[int]:
    """Sadly this is for single bit error only"""
    
    err_prob = random.randint(1,100)
    if err_prob < 51:
        print("Inducing error for test.")
        while True:
            err = random.randint(0, code_word[0])
            if err not in code_word:
                code_word.append(err)
                _, code_word = sort_n_get_deg(code_word)
                return code_word
    else:
        return code_word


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
    tmp = [f"x^{exp}" for exp in lst]
    return " + ".join(tmp)


def division(divisor: list[int], dividend: list[int]) -> list[int]:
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
        print(f"({show_poly(remainder)}) MOD ({show_poly(shifted_divisor)}) = ", end="")

        remainder = xor(remainder, shifted_divisor)
        print(f"({show_poly(remainder)})\n")

    return remainder


def encode(shifted_dataword: list[int], remainder: list[int]) -> list[int]:
    return xor(shifted_dataword, remainder)

def decode(code_word: list[int], divisor: list[int]) -> list[int]:
    return division(divisor, code_word)

def main() -> None:
    divisor = [4, 3, 1, 0]   # x^4 + x^3 + x + 1 (degree 4)
    dividend = [3, 0]        # x^3 + 1 (degree 3)

    deg_dsor, _ = sort_n_get_deg(divisor)

    print("\nFor encoding CRC,")
    print(f"Divide the dataword shifted by divisor degree ({deg_dsor}) by divisor.")
    print(f"Dataword: {show_poly(dividend)}\nDivisor : {show_poly(divisor)}")

    shifted_dividend = left_shift(dividend, shift_by=deg_dsor)
    print(f"Shifted Dataword: {show_poly(shifted_dividend)}\n")

    remainder = division(divisor, shifted_dividend)
    print(f"CRC Remainder: {show_poly(remainder)} -> {remainder}")

    code_word = encode(shifted_dividend, remainder)
    print(f"Transmitted Codeword: {show_poly(code_word)} -> {code_word}\n")

    code_word = error_induction(code_word)

    print(f"On receiver end\nDecoding...\n")
    rem_dec = decode(code_word, divisor)
    print(f"Remainder: {show_poly(rem_dec)}")

    if rem_dec:
        print("Non zero remainder indicates error in transmission")
    else:
        print("Zero remainder indicates no error in intransmisison")


if __name__ == "__main__":
    main()