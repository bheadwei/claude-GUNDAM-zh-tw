import mod_a  # type: ignore[import]  # -- 型別未提供  # noqa: F401 -- 匯入時註冊
import mod_b  # noqa: F401 -- 匯入時註冊  # type: ignore[import]  # -- 型別未提供
import mod_c  # type: ignore[import]  # -- 型別未提供  # ruff: ignore[F401] -- 匯入時註冊
