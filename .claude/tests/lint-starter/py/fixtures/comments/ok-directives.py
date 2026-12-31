import os  # noqa: F401 -- 匯入時會註冊外掛

total: int = "a"  # type: ignore[assignment]  # -- 第三方型別標錯
other: int = "b"  # type: ignore[assignment] -- 第三方型別標錯
print(total, other)  # noqa: T201, E501 -- CLI 要印結果
print(total)  # ruff: ignore[T201] -- CLI 要印結果
# ruff: disable[T201] -- CLI 要印結果
print(other)
# ruff: enable[T201]
