# lib/template-update.sh 的案例。由 run-tests.sh 的「模板新版提醒」那節載入，不能單獨執行。

reset
expect_not_contains "TEMPLATE_UPDATE_CHECK=off → 不提醒模板有新版" "模板有新版" \
    "$(run session-start.sh '{}' TEMPLATE_UPDATE_CHECK=off)"
