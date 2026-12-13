"""Запуск Terraform с короткоживущим IAM-токеном из официального yc CLI."""

import os
import pathlib
import shutil
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parents[1]
yc = shutil.which("yc") or "/private/tmp/ipr-hw4-tools/yc"
terraform = shutil.which("terraform") or "/private/tmp/ipr-hw4-tools/terraform"
res = subprocess.run([yc, "iam", "create-token"], text=True, capture_output=True)
if res.returncode:
    print("Не удалось получить IAM-токен. Выполните yc init.", file=sys.stderr)
    sys.exit(1)
env = dict(os.environ)
env["YC_TOKEN"] = res.stdout.strip()
sys.exit(subprocess.call([terraform] + sys.argv[1:], cwd=root / "terraform", env=env))
