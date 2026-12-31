LIMIT = 3
"""供應商上限。"""

if LIMIT:
    NAME = "a"
    """模組層條件內的說明。"""


class Config:
    retries: int = 3
    """重試次數。"""


def build():
    """建立設定類別。"""

    class Built:
        size = 1
        """大小。"""

    text = "一般字串"
    print(
        "參數字串"
    )
    return Built, text
