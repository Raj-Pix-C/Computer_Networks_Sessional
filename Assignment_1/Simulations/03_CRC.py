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
    a = [x for x in a if x not in common]
    b = [y for y in b if y not in common]
    a.extend(b)
    return a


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
        remainder = xor(remainder, shifted_divisor)

    return remainder


def encode(dataword: list, remainder: list) -> list:
    code_word = dataword[:]
    code_word.extend(remainder)

    return code_word


def main() -> None:
    divisor = [3, 1, 0]   # x^3 + x + 1
    dividend = [3, 0]     # x^3 + 1

    shifted_dividend = left_shift(dividend)
    remainder = division(divisor, shifted_dividend)
    code_word = encode(shifted_dividend, remainder)
    print(code_word)


if __name__ == "__main__":
    main()