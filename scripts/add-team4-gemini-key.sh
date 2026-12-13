#!/usr/bin/env bash
# 이미 있는 team4의 spring-auth 시크릿에 GEMINI_API_KEY만 넣거나 바꾼다. 다른 키는 그대로 둔다.
# 입력한 값은 화면, 파일, Git, 프로세스 목록에 남지 않는다.
set -euo pipefail

KUBECTL=(kubectl --context classroom-team4 -n team4)

if [[ -z "$("${KUBECTL[@]}" get secret spring-auth --ignore-not-found -o name)" ]]; then
  echo "spring-auth가 없어요. scripts/create-team4-secret.sh를 먼저 실행하세요."
  exit 1
fi

read -rsp "Gemini 키: " GEMINI_API_KEY; echo
GEMINI_API_KEY=$(printf '%s' "$GEMINI_API_KEY" | tr -d '[:space:]')
if [[ -z "$GEMINI_API_KEY" ]]; then
  echo "키가 비어 있어서 아무것도 바꾸지 않았어요."
  exit 1
fi

ENCODED=$(printf '%s' "$GEMINI_API_KEY" | base64 | tr -d '\n')
"${KUBECTL[@]}" patch secret spring-auth --type merge \
  --patch-file=<(printf '{"data":{"GEMINI_API_KEY":"%s"}}' "$ENCODED")

echo "키를 넣었어요. 앱이 이미 gemini 모드로 떠 있다면 아래 명령으로 다시 시작해야 새 키를 읽어요."
echo "kubectl --context classroom-team4 -n team4 rollout restart deployment/spring"
