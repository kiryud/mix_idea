#!/usr/bin/env bash
# team4 공간에 spring-auth 시크릿을 한 번 만든다. 입력한 값은 화면, 파일, Git에 남지 않는다.
# DB 계정과 비밀번호는 교수님이 팀별로 전달한 값을 쓴다. 다른 팀이나 공용(team) 공간의 시크릿을 복사하지 않는다.
# JWT_SECRET, SHA_KEY, AES_KEY는 새로 무작위로 만든다. 나중에 바꾸면 기존 로그인과 암호화된 데이터를 읽지 못한다.
set -euo pipefail

KUBECTL=(kubectl --context classroom-team4 -n team4)

existing=$("${KUBECTL[@]}" get secret spring-auth --ignore-not-found -o name)
if [[ -n "$existing" ]]; then
  echo "spring-auth가 이미 있어요. 덮어쓰지 않고 끝냅니다."
  exit 1
fi

read -rsp "DB 계정: " DB_USERNAME; echo
read -rsp "DB 비밀번호: " DB_PASSWORD; echo
read -rsp "Gemini 키 (아직 없으면 Enter): " GEMINI_API_KEY; echo
if [[ -z "$DB_USERNAME" || -z "$DB_PASSWORD" ]]; then
  echo "DB 계정과 비밀번호는 꼭 필요해요."
  exit 1
fi

JWT_SECRET=$(openssl rand -base64 48)
SHA_KEY=$(openssl rand -hex 32)
AES_KEY=$(openssl rand -hex 16)

values() {
  printf 'DB_USERNAME=%s\nDB_PASSWORD=%s\n' "$DB_USERNAME" "$DB_PASSWORD"
  printf 'JWT_SECRET=%s\nSHA_KEY=%s\nAES_KEY=%s\n' "$JWT_SECRET" "$SHA_KEY" "$AES_KEY"
  if [[ -n "$GEMINI_API_KEY" ]]; then printf 'GEMINI_API_KEY=%s\n' "$GEMINI_API_KEY"; fi
}

# 명령 인자 대신 파이프로 넘겨 프로세스 목록에 값이 보이지 않게 한다.
"${KUBECTL[@]}" create secret generic spring-auth --from-env-file=<(values)
