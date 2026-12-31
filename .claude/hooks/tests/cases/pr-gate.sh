# lib/pr-gate.sh 的案例。由 run-tests.sh 的「PR 閘門」那節載入，不能單獨執行。

reset
expect_eq "gh pr view 不算開 PR → 沒有輸出" "" \
    "$(run pre-tool-use.sh '{"tool_name":"Bash","tool_input":{"command":"gh pr view 1"}}')"
