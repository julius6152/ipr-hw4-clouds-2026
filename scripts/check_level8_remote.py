"""Проверки из bastion-ВМ. JSON-строки попадают в реальный serial log ВМ."""

import datetime
import json
import pathlib
import shlex
import socket
import subprocess
import time
import urllib.request

config = json.loads(pathlib.Path("/opt/hw4/config.json").read_text())
events = []


def record(step, **values):
    event = {"time": datetime.datetime.now(datetime.timezone.utc).isoformat(), "step": step, **values}
    events.append(event)
    pathlib.Path("/opt/hw4/evidence.json").write_text(json.dumps(events, ensure_ascii=False, indent=2))
    print("HW4_EVIDENCE " + json.dumps(event, ensure_ascii=False), flush=True)


def ssh(ip, command):
    return subprocess.run(["ssh", "-i", "/root/.ssh/hw4-key", "-o", "StrictHostKeyChecking=accept-new", "-o", "ConnectTimeout=5", "-o", "BatchMode=yes", "ubuntu@" + ip, command], text=True, capture_output=True, timeout=20)


def get():
    with urllib.request.urlopen("http://" + config["balancer_ip"] + "/", timeout=8) as response:
        return json.load(response)


try:
    record("private_backends", instances=config["web_instances"], source=socket.gethostname())
    for vm in config["web_instances"]:
        for i in range(30):
            res = ssh(vm["private_ip"], "hostname\nip -brief address\nsystemctl is-active hw4-web hw4-proxy")
            if res.returncode == 0:
                break
            time.sleep(2)
        assert res.returncode == 0, res.stderr + res.stdout
        record("vm_ssh", host=vm["name"], command="hostname; ip -brief address; systemctl is-active hw4-web hw4-proxy", output=res.stdout.strip())
    names = set()
    for i in range(60):
        try:
            response = get()
            names.add(response["hostname"])
            record("balanced_request", response=response)
            if len(names) == 2:
                break
        except Exception as error:
            record("waiting_for_balancer", error=type(error).__name__)
        time.sleep(2)
    assert len(names) == 2, "Не получены ответы обеих ВМ"
    for vm in config["web_instances"]:
        try:
            with socket.create_connection((vm["private_ip"], 8080), timeout=3):
                raise AssertionError("Прямое соединение с приложением разрешено")
        except (TimeoutError, socket.timeout):
            record("direct_access_blocked", target=vm["private_ip"] + ":8080", error="Connection timed out", source=socket.gethostname())
    try:
        res = ssh(config["web_instances"][0]["private_ip"], "sudo systemctl stop hw4-proxy")
        assert res.returncode == 0, res.stderr
        record("service_stopped", host=config["web_instances"][0]["name"])
        time.sleep(12)
        remaining = []
        for i in range(12):
            response = get()
            remaining.append(response["hostname"])
            record("failover_request", response=response)
        assert len(set(remaining)) == 1 and remaining[0].endswith("web-2"), remaining
        record("failover_passed", hostname=remaining[0], requests=len(remaining))
    finally:
        res = ssh(config["web_instances"][0]["private_ip"], "sudo systemctl start hw4-proxy")
        record("service_restored", exit_code=res.returncode)
        assert res.returncode == 0, res.stderr
    record("SUCCESS", level=8)
except Exception as error:
    record("FAILED", error=type(error).__name__, detail=str(error))
    raise
