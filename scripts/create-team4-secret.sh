#!/usr/bin/env bash
# team4 공간에 mysql-auth, spring-auth 시크릿을 만든다 (교수님 예제 bootstrap-secrets.py app과 같은 이름과 키).
# 값은 무작위로 만들고 화면, 파일, Git에 남기지 않는다. 이미 있는 시크릿은 덮어쓰지 않는다.
# MySQL 볼륨이 생긴 뒤에는 mysql-auth를 지우고 다시 만들지 않는다. DB 안의 비밀번호는 바뀌지 않아 접속이 끊긴다.
set -euo pipefail

KUBECTL=(kubectl --context classroom-team4 -n team4)

exists() { [[ -n "$("${KUBECTL[@]}" get secret "$1" --ignore-not-found -o name)" ]]; }
urlsafe() { openssl rand -base64 "$1" | tr -d '=\n' | tr '+/' '-_'; }

# 조회가 실패하면(접속 오류 등) 여기서 멈춘다.
"${KUBECTL[@]}" get secrets -o name >/dev/null

if exists mysql-auth; then
  echo "mysql-auth가 이미 있어서 그대로 둡니다."
else
  MYSQL_PASSWORD=$(urlsafe 32)
  MYSQL_ROOT_PASSWORD=$(urlsafe 40)
  "${KUBECTL[@]}" create secret generic mysql-auth --from-env-file=<(
    printf 'MYSQL_DATABASE=idea_team4_main\nMYSQL_USER=idea_team4\n'
    printf 'MYSQL_PASSWORD=%s\nMYSQL_ROOT_PASSWORD=%s\n' "$MYSQL_PASSWORD" "$MYSQL_ROOT_PASSWORD"
  )
fi

if exists spring-auth; then
  echo "spring-auth가 이미 있어서 그대로 둡니다."
else
  read -rsp "Gemini 키 (아직 없으면 Enter): " GEMINI_API_KEY; echo
  JWT_SECRET=$(openssl rand -base64 64 | tr -d '\n')
  SHA_KEY=$(urlsafe 32)
  AES_KEY=$(openssl rand -hex 16)
  "${KUBECTL[@]}" create secret generic spring-auth --from-env-file=<(
    printf 'JWT_SECRET=%s\nSHA_KEY=%s\nAES_KEY=%s\n' "$JWT_SECRET" "$SHA_KEY" "$AES_KEY"
    if [[ -n "$GEMINI_API_KEY" ]]; then printf 'GEMINI_API_KEY=%s\n' "$GEMINI_API_KEY"; fi
  )
fi
