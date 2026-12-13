"""GitHub Actions 실행 화면(Summary)에 JUnit 테스트 결과 표를 남긴다.

사용법: python3 scripts/ci-test-summary.py [HTML 리포트 다운로드 주소]
build/test-results/test/*.xml 을 읽어 전체/통과/실패/건너뜀 수와 실패 목록을 적는다.
"""

import glob
import os
import sys
import xml.etree.ElementTree as ET


def main() -> None:
    report_url = sys.argv[1] if len(sys.argv) > 1 else ""
    total = failed = skipped = 0
    failures = []
    for path in sorted(glob.glob("build/test-results/test/*.xml")):
        suite = ET.parse(path).getroot()
        for case in suite.iter("testcase"):
            total += 1
            problem = case.find("failure")
            if problem is None:
                problem = case.find("error")
            if problem is not None:
                failed += 1
                message = (problem.get("message") or "").splitlines()[0:1]
                failures.append((case.get("classname", ""), case.get("name", ""), message[0] if message else ""))
            elif case.find("skipped") is not None:
                skipped += 1

    passed = total - failed - skipped
    status = "SUCCESS" if total > 0 and failed == 0 else ("NO TESTS" if total == 0 else "FAILURE")
    lines = [
        "## Lint and Test summary",
        "",
        "| 결과 | 전체 | 통과 | 실패 | 건너뜀 |",
        "| --- | --- | --- | --- | --- |",
        f"| {status} | {total} | {passed} | {failed} | {skipped} |",
        "",
    ]
    if failures:
        lines += ["### 실패한 테스트", "", "| 클래스 | 테스트 | 메시지 |", "| --- | --- | --- |"]
        for cls, name, msg in failures:
            safe = msg.replace("|", "\\|")[:200]
            lines.append(f"| {cls.rsplit('.', 1)[-1]} | {name} | {safe} |")
        lines.append("")
    if report_url:
        lines.append(f"[HTML 리포트 받기]({report_url})")
    text = "\n".join(lines) + "\n"
    print(text)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as f:
            f.write(text)


if __name__ == "__main__":
    main()
