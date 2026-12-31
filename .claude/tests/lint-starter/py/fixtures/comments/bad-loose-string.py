def total(items):
    result = 0
    """加總金額"""
    for item in items:
        "逐筆累加"
        result += item
    if result:
        "有金額"
    try:
        result += 0
    except ValueError:
        "不會發生"
    b"bytes"
    f"合計 {result}"
    return result


def first_bytes():
    b"not a docstring"


class Cart:
    def clear(self):
        self.items = []
        "清空"
