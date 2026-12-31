# why: 用輪詢，對方 API 沒有重送機制
# why: Safari 17 的 flex gap 有 bug，改用 margin
LIMIT = 3


def threshold():
    # why: 0.7 = 供應商建議門檻
    return 0.7
