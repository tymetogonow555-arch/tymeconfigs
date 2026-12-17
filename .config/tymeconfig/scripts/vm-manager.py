#!/usr/bin/env python3
"""
Multi-VM QEMU/KVM Manager for tymeconfig v2.
All instances (including Secret Hyprland VMs, Full-PC Arch Clones, and ISO VMs) run inside isolated QEMU/KVM VMs,
controlled directly inside the Dashboard VMs tab via QMP + inline screendump console.
"""

from __future__ import annotations

import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import time
import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional

HOME = Path(os.environ.get("HOME", "/home/tyme"))
BASE_DIR = HOME / ".local/share/tyme-vms"
INSTANCES_DIR = BASE_DIR / "instances"
REGISTRY_PATH = BASE_DIR / "vms.json"
SCRIPTS_DIR = Path(__file__).resolve().parent
CLONE_PC_SCRIPT = SCRIPTS_DIR / "vm-clone-pc.sh"
SECRET_HYPR_SCRIPT = SCRIPTS_DIR / "vm-build-secret-hypr.sh"

OVMF_CODE = "/usr/share/edk2/x64/OVMF_CODE.4m.fd"
OVMF_VARS_SRC = "/usr/share/edk2/x64/OVMF_VARS.4m.fd"
RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))


def ensure_dirs() -> None:
    INSTANCES_DIR.mkdir(parents=True, exist_ok=True)


def load_registry() -> List[Dict[str, Any]]:
    ensure_dirs()
    if not REGISTRY_PATH.exists():
        return []
    try:
        data = json.loads(REGISTRY_PATH.read_text())
        return data if isinstance(data, list) else []
    except Exception:
        return []


def save_registry(vms: List[Dict[str, Any]]) -> None:
    ensure_dirs()
    tmp = REGISTRY_PATH.with_suffix(".tmp")
    tmp.write_text(json.dumps(vms, indent=2) + "\n")
    os.replace(tmp, REGISTRY_PATH)


def find_vm(vms: List[Dict[str, Any]], vm_id: str) -> Optional[Dict[str, Any]]:
    for v in vms:
        if v.get("id") == vm_id:
            return v
    return None


def pid_alive(pid: Optional[int]) -> bool:
    if not pid or pid <= 0:
        return False
    try:
        os.kill(pid, 0)
        stat_p = Path(f"/proc/{pid}/stat")
        if stat_p.exists():
            txt = stat_p.read_text(errors="ignore")
            rp = txt.rfind(")")
            if rp != -1 and len(txt) > rp + 2 and txt[rp + 2] == "Z":
                return False
        return True
    except OSError:
        return False


def read_pid_file(path: Path) -> Optional[int]:
    if not path.exists():
        return None
    try:
        return int(path.read_text().strip())
    except Exception:
        return None


def qmp_cmd(sock_path: Path, execute: str, arguments: Optional[dict] = None, timeout: float = 1.5) -> dict:
    if not sock_path.exists():
        return {"error": "QMP socket not found"}
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(timeout)
    try:
        s.connect(str(sock_path))
        buf = b""
        while b"\n" not in buf:
            chunk = s.recv(4096)
            if not chunk:
                break
            buf += chunk
        s.sendall((json.dumps({"execute": "qmp_capabilities"}) + "\n").encode())
        buf = b""
        while b"\n" not in buf:
            chunk = s.recv(4096)
            if not chunk:
                break
            buf += chunk
        payload: Dict[str, Any] = {"execute": execute}
        if arguments:
            payload["arguments"] = arguments
        s.sendall((json.dumps(payload) + "\n").encode())
        buf = b""
        while b"\n" not in buf:
            chunk = s.recv(4096)
            if not chunk:
                break
            buf += chunk
        for line in buf.decode(errors="ignore").splitlines():
            line = line.strip()
            if not line:
                continue
            obj = json.loads(line)
            if "return" in obj or "error" in obj:
                return obj
        return {}
    except Exception as exc:
        return {"error": str(exc)}
    finally:
        s.close()


def detect_host_hypr_env() -> Dict[str, str]:
    env = dict(os.environ)
    if not env.get("WAYLAND_DISPLAY"):
        for p in sorted(RUNTIME_DIR.glob("wayland-*")):
            if not p.name.endswith(".lock") and p.is_socket():
                env["WAYLAND_DISPLAY"] = p.name
                break
    if not env.get("HYPRLAND_INSTANCE_SIGNATURE"):
        hdir = RUNTIME_DIR / "hypr"
        if hdir.is_dir():
            for d in sorted(hdir.iterdir()):
                if d.is_dir() and (d / ".socket.sock").exists():
                    env["HYPRLAND_INSTANCE_SIGNATURE"] = d.name
                    break
    if not env.get("DISPLAY") and Path("/tmp/.X11-unix/X0").exists():
        env["DISPLAY"] = ":0"
    return env


def _ensure_polkit_agent(env: Dict[str, str]) -> None:
    chk = subprocess.run(["pgrep", "-f", "polkit.*authentication-agent"], stdout=subprocess.DEVNULL)
    if chk.returncode == 0:
        return
    agent_env = dict(env)
    agent_env.setdefault("GDK_BACKEND", "wayland,x11")
    for agent in (
        "/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1",
        "/usr/lib/polkit-kde-authentication-agent-1",
    ):
        if Path(agent).exists():
            subprocess.Popen(
                [agent],
                env=agent_env,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            time.sleep(1.0)
            return


def _launch_privileged_clone(script_path: Path, vdir: Path, user: str, env: Dict[str, str]) -> int:
    _ensure_polkit_agent(env)
    log_path = vdir / "clone.log"
    done_path = vdir / "clone.done"
    fail_path = vdir / "clone.fail"
    wrapper = (
        "pkexec \"$1\" \"$2\" \"$3\" >>\"$4\" 2>&1; rc=$?; "
        "if [ \"$rc\" -ne 0 ] && [ ! -f \"$5\" ] && [ ! -f \"$6\" ]; then "
        "echo \"[auth] pkexec failed (exit $rc), falling back to kitty sudo...\" >>\"$4\"; "
        "if command -v kitty >/dev/null 2>&1; then "
        "kitty --title 'VM Clone Auth (sudo)' -e sudo \"$1\" \"$2\" \"$3\" >>\"$4\" 2>&1; rc=$?; "
        "fi; "
        "fi; "
        "if [ \"$rc\" -ne 0 ] && [ ! -f \"$5\" ]; then printf 'failed\\n' >\"$6\"; fi"
    )
    proc = subprocess.Popen(
        ["bash", "-c", wrapper, "_", str(script_path), str(vdir), user, str(log_path), str(done_path), str(fail_path)],
        env=env,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    return proc.pid


def discover_isos() -> List[Dict[str, str]]:
    found: List[Dict[str, str]] = []
    seen = set()
    for d in (HOME / "Downloads", HOME / "ISOs", HOME / "iso", HOME):
        if not d.is_dir():
            continue
        for p in sorted(d.glob("*.iso")):
            sp = str(p)
            if sp not in seen:
                seen.add(sp)
                sz = round(p.stat().st_size / (1024 * 1024 * 1024), 2) if p.exists() else 0
                found.append({"path": sp, "label": f"{p.name} ({sz} GB)"})
    return found


def tail_log(path: Path, max_lines: int = 16) -> str:
    if not path.exists():
        return ""
    try:
        lines = path.read_text(errors="ignore").splitlines()
        return "\n".join(lines[-max_lines:])
    except Exception:
        return ""


def _fmt_duration(sec: int) -> str:
    sec = max(0, int(sec))
    h, rem = divmod(sec, 3600)
    m, s = divmod(rem, 60)
    if h > 0:
        return f"~{h}h {m}m"
    if m > 0:
        return f"~{m}m {s:02d}s"
    return f"~{s}s"


def _populate_clone_progress(out: Dict[str, Any], vdir: Path) -> None:
    disk_p = vdir / "disk.img"
    copied_bytes = disk_p.stat().st_blocks * 512 if disk_p.exists() else 0
    meta_p = vdir / "clone.meta.json"
    if not meta_p.exists():
        out["progressPct"] = 2
        out["copiedGb"] = 0
        out["totalGb"] = 0
        out["rateMBs"] = 0
        out["elapsedSec"] = 0
        out["etaSec"] = None
        out["etaText"] = "Waiting for pkexec auth..."
        return
    try:
        meta = json.loads(meta_p.read_text())
    except Exception:
        out["etaText"] = "Initializing..."
        return

    now = time.time()
    total_bytes = max(1, int(meta.get("totalBytes", 1)))
    start_ep = float(meta.get("startEpoch", now))
    copy_ep = float(meta.get("copyStartEpoch", 0))
    stage = int(meta.get("stage", 1))
    is_secret = out.get("type") == "secret-hypr"
    copy_stage = 4 if is_secret else 5

    elapsed = max(0, int(now - start_ep))
    rate_bps = 0.0
    if stage < copy_stage:
        pct = min(10, stage * 3)
        eta_sec = int(total_bytes / (350 * 1024 * 1024) + 18)
    elif stage == copy_stage:
        frac = min(1.0, copied_bytes / total_bytes)
        pct = 10 + int(80 * frac)
        copy_elapsed = now - copy_ep if copy_ep > 0 else 0
        if copy_elapsed > 1.5 and copied_bytes > 16 * 1024 * 1024:
            rate_bps = copied_bytes / copy_elapsed
            rem_bytes = max(0, total_bytes - copied_bytes)
            eta_sec = int(rem_bytes / rate_bps + 12)
        else:
            eta_sec = int(total_bytes / (350 * 1024 * 1024) + 15)
    elif stage == 6:
        pct = 92
        eta_sec = 12
    else:
        pct = 96
        eta_sec = 6

    out["progressPct"] = max(1, min(99, pct))
    out["copiedGb"] = round(copied_bytes / (1024 ** 3), 2)
    out["totalGb"] = round(total_bytes / (1024 ** 3), 2)
    out["rateMBs"] = round(rate_bps / (1024 * 1024), 1)
    out["elapsedSec"] = elapsed
    out["etaSec"] = eta_sec
    out["etaText"] = _fmt_duration(eta_sec)


def get_vm_status(vm: Dict[str, Any]) -> Dict[str, Any]:
    vdir = INSTANCES_DIR / vm["id"]
    out = dict(vm)
    vtype = vm.get("type", "qemu")

    clone_pid = read_pid_file(vdir / "clone.pid")
    if vm.get("cloning") and not (vdir / "clone.done").exists() and not (vdir / "clone.fail").exists():
        if pid_alive(clone_pid):
            out["status"] = "cloning"
            out["pid"] = clone_pid
            out["logTail"] = tail_log(vdir / "clone.log", 16)
            _populate_clone_progress(out, vdir)
            return out
        out["logTail"] = tail_log(vdir / "clone.log", 16)
        chk = subprocess.run(["pgrep", "-f", f"vm-(clone-pc|build-secret-hypr)\\.sh.*{vm['id']}"], stdout=subprocess.DEVNULL)
        if chk.returncode == 0:
            out["status"] = "cloning"
            _populate_clone_progress(out, vdir)
            return out
        out["status"] = "clone_failed"
        try:
            (vdir / "clone.fail").write_text("exited\n")
        except Exception:
            pass
        if not out["logTail"]:
            out["logTail"] = "Build/clone process exited before finishing (check pkexec / polkit auth)."
        return out

    if (vdir / "clone.fail").exists() or (vtype in ("secret-hypr", "arch-clone") and not (vdir / "disk.img").exists()):
        out["status"] = "clone_failed"
        out["logTail"] = tail_log(vdir / "clone.log", 16) or "Build/clone did not complete (missing disk.img). Delete and retry."
        return out

    pid = read_pid_file(vdir / "qemu.pid")
    alive = pid_alive(pid)
    out["pid"] = pid if alive else None
    if alive:
        res = qmp_cmd(vdir / "qmp.sock", "query-status", timeout=0.5)
        st = (res.get("return") or {}).get("status", "running")
        out["status"] = "paused" if st == "paused" else "running"
    else:
        out["status"] = "stopped"

    disk_p = vdir / "disk.img"
    out["diskExists"] = disk_p.exists()
    out["diskActualGb"] = round(disk_p.stat().st_blocks * 512 / (1024 ** 3), 2) if disk_p.exists() else 0
    out["qmpSock"] = str(vdir / "qmp.sock")
    vnc_file = vdir / "vnc.disp"
    out["vncDisplay"] = int(vnc_file.read_text().strip()) if vnc_file.exists() else None
    out["logTail"] = tail_log(
        vdir / "clone.log" if vtype in ("arch-clone", "secret-hypr") and not alive and (vdir / "clone.log").exists() else vdir / "qemu.log",
        14,
    )
    return out


def cmd_list() -> dict:
    vms = load_registry()
    dirty = False
    enriched = []
    for vm in vms:
        info = get_vm_status(vm)
        if vm.get("cloning") and info.get("status") != "cloning":
            vm["cloning"] = False
            dirty = True
        enriched.append(info)
    if dirty:
        save_registry(vms)
    return {"ok": True, "vms": enriched, "isos": discover_isos()}


def _new_id(prefix: str) -> str:
    return f"{prefix}-{uuid.uuid4().hex[:6]}"


def cmd_create_qemu(req: dict) -> dict:
    vms = load_registry()
    vid = _new_id("vm")
    vdir = INSTANCES_DIR / vid
    vdir.mkdir(parents=True, exist_ok=True)

    name = str(req.get("name") or f"VM {len(vms) + 1}").strip()
    ram_mb = max(512, int(req.get("ramMb") or 4096))
    cpus = max(1, int(req.get("cpus") or 4))
    disk_gb = max(0, int(req.get("diskGb") or 40))
    uefi = bool(req.get("uefi", True))
    iso_path = str(req.get("isoPath") or "").strip()
    ssh_port = int(req.get("sshPort") or 0)

    if disk_gb > 0:
        subprocess.run(["truncate", "-s", f"{disk_gb}G", str(vdir / "disk.img")], check=True)
    if uefi and Path(OVMF_VARS_SRC).exists():
        shutil.copyfile(OVMF_VARS_SRC, vdir / "OVMF_VARS.4m.fd")

    vm = {
        "id": vid,
        "name": name,
        "type": "qemu",
        "ramMb": ram_mb,
        "cpus": cpus,
        "diskGb": disk_gb,
        "uefi": uefi,
        "isoPath": iso_path,
        "sshPort": ssh_port,
        "createdAt": int(time.time()),
    }
    vms.append(vm)
    save_registry(vms)

    if req.get("bootNow"):
        return cmd_start({"id": vid})
    return {"ok": True, "vm": get_vm_status(vm)}


def _launch_sudo_clone(script_path: Path, vdir: Path, user: str, sudo_pass: str) -> tuple[Optional[int], str]:
    if not sudo_pass:
        return None, "Sudo password is required"
    try:
        chk = subprocess.run(
            ["sudo", "-S", "-p", "", "-v"],
            input=(sudo_pass + "\n").encode(),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            timeout=5,
        )
    except Exception as exc:
        return None, f"sudo check failed: {exc}"
    if chk.returncode != 0:
        err = (chk.stderr or b"").decode(errors="ignore").strip()
        return None, err or "Incorrect sudo password"

    log_f = open(vdir / "clone.log", "a")
    proc = subprocess.Popen(
        ["sudo", "-S", "-p", "", str(script_path), str(vdir), user],
        stdin=subprocess.PIPE,
        stdout=log_f,
        stderr=log_f,
        start_new_session=True,
    )
    log_f.close()
    if proc.stdin is not None:
        try:
            proc.stdin.write((sudo_pass + "\n").encode())
            proc.stdin.flush()
            proc.stdin.close()
        except Exception:
            pass
    return proc.pid, ""


def cmd_create_secret_hypr(req: dict) -> dict:
    vms = load_registry()
    vid = _new_id("shypr")
    vdir = INSTANCES_DIR / vid
    vdir.mkdir(parents=True, exist_ok=True)

    count_s = sum(1 for v in vms if v.get("type") == "secret-hypr") + 1
    name = str(req.get("name") or f"Secret Hyprland VM #{count_s}").strip()
    ram_mb = max(2048, int(req.get("ramMb") or 4096))
    cpus = max(2, int(req.get("cpus") or 4))

    if Path(OVMF_VARS_SRC).exists():
        shutil.copyfile(OVMF_VARS_SRC, vdir / "OVMF_VARS.4m.fd")

    # Fast CoW reflink if a built Secret Hyprland VM already exists (stopped)
    base_src = None
    for v in vms:
        if v.get("type") == "secret-hypr" and not v.get("cloning"):
            bdir = INSTANCES_DIR / v["id"]
            if (bdir / "disk.img").exists() and not (bdir / "clone.fail").exists():
                bpid = read_pid_file(bdir / "qemu.pid")
                if not pid_alive(bpid):
                    base_src = bdir
                    break

    if base_src is not None and not req.get("fresh", False):
        subprocess.run(["cp", "--reflink=auto", str(base_src / "disk.img"), str(vdir / "disk.img")], check=True)
        (vdir / "clone.done").write_text("ok\n")
        (vdir / "clone.log").write_text(f"Instant CoW reflink from {base_src.name}\n[DONE] Ready!\n")
        vm = {
            "id": vid,
            "name": name,
            "type": "secret-hypr",
            "ramMb": ram_mb,
            "cpus": cpus,
            "diskGb": 40,
            "uefi": True,
            "isoPath": "",
            "sshPort": 0,
            "cloning": False,
            "createdAt": int(time.time()),
        }
        vms.append(vm)
        save_registry(vms)
        if req.get("bootNow", True):
            return cmd_start({"id": vid})
        return {"ok": True, "vm": get_vm_status(vm)}

    sudo_pass = str(req.get("sudoPass") or "")
    pid, err = _launch_sudo_clone(SECRET_HYPR_SCRIPT, vdir, os.environ.get("USER", "tyme"), sudo_pass)
    if pid is None:
        shutil.rmtree(vdir, ignore_errors=True)
        return {"ok": False, "error": err}

    vm = {
        "id": vid,
        "name": name,
        "type": "secret-hypr",
        "ramMb": ram_mb,
        "cpus": cpus,
        "diskGb": 40,
        "uefi": True,
        "isoPath": "",
        "sshPort": 0,
        "cloning": True,
        "createdAt": int(time.time()),
    }
    vms.append(vm)
    save_registry(vms)
    (vdir / "clone.pid").write_text(str(pid))
    return {"ok": True, "vm": get_vm_status(vm)}


def cmd_copy_arch(req: dict) -> dict:
    vms = load_registry()
    vid = _new_id("archclone")
    vdir = INSTANCES_DIR / vid
    vdir.mkdir(parents=True, exist_ok=True)

    count_c = sum(1 for v in vms if v.get("type") == "arch-clone") + 1
    name = str(req.get("name") or f"Arch PC Clone #{count_c}").strip()
    ram_mb = max(2048, int(req.get("ramMb") or 6144))
    cpus = max(2, int(req.get("cpus") or 4))

    if Path(OVMF_VARS_SRC).exists():
        shutil.copyfile(OVMF_VARS_SRC, vdir / "OVMF_VARS.4m.fd")

    sudo_pass = str(req.get("sudoPass") or "")
    pid, err = _launch_sudo_clone(CLONE_PC_SCRIPT, vdir, os.environ.get("USER", "tyme"), sudo_pass)
    if pid is None:
        shutil.rmtree(vdir, ignore_errors=True)
        return {"ok": False, "error": err}

    vm = {
        "id": vid,
        "name": name,
        "type": "arch-clone",
        "ramMb": ram_mb,
        "cpus": cpus,
        "diskGb": 0,
        "uefi": True,
        "isoPath": "",
        "sshPort": 0,
        "cloning": True,
        "createdAt": int(time.time()),
    }
    vms.append(vm)
    save_registry(vms)
    (vdir / "clone.pid").write_text(str(pid))
    return {"ok": True, "vm": get_vm_status(vm)}


def cmd_clone_reflink(req: dict) -> dict:
    vms = load_registry()
    src = find_vm(vms, str(req.get("id", "")))
    if not src:
        return {"ok": False, "error": "Source VM not found"}
    sdir = INSTANCES_DIR / src["id"]
    if pid_alive(read_pid_file(sdir / "qemu.pid")):
        return {"ok": False, "error": "Stop the VM before CoW cloning it"}
    if not (sdir / "disk.img").exists():
        return {"ok": False, "error": "Source VM has no disk.img"}

    vid = _new_id("clone")
    vdir = INSTANCES_DIR / vid
    vdir.mkdir(parents=True, exist_ok=True)
    subprocess.run(["cp", "--reflink=auto", str(sdir / "disk.img"), str(vdir / "disk.img")], check=True)
    if (sdir / "OVMF_VARS.4m.fd").exists():
        shutil.copyfile(sdir / "OVMF_VARS.4m.fd", vdir / "OVMF_VARS.4m.fd")

    vm = {
        "id": vid,
        "name": f"{src['name']} (Copy)",
        "type": src.get("type", "qemu"),
        "ramMb": src.get("ramMb", 4096),
        "cpus": src.get("cpus", 4),
        "diskGb": src.get("diskGb", 40),
        "uefi": src.get("uefi", True),
        "isoPath": src.get("isoPath", ""),
        "sshPort": 0,
        "createdAt": int(time.time()),
    }
    vms.append(vm)
    save_registry(vms)
    return {"ok": True, "vm": get_vm_status(vm)}


def _alloc_vnc_display() -> int:
    for disp in range(10, 99):
        port = 5900 + disp
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            if s.connect_ex(("127.0.0.1", port)) != 0:
                return disp
    return 10


def cmd_start(req: dict) -> dict:
    vms = load_registry()
    vm = find_vm(vms, str(req.get("id", "")))
    if not vm:
        return {"ok": False, "error": "VM not found"}

    vdir = INSTANCES_DIR / vm["id"]
    if vm.get("cloning") or (not (vdir / "disk.img").exists() and not vm.get("isoPath")):
        return {"ok": False, "error": "VM build still in progress or missing disk/ISO"}

    pid = read_pid_file(vdir / "qemu.pid")
    if pid_alive(pid):
        return {"ok": True, "vm": get_vm_status(vm)}

    qmp_sock = vdir / "qmp.sock"
    if qmp_sock.exists():
        qmp_sock.unlink()

    vnc_disp = _alloc_vnc_display()
    (vdir / "vnc.disp").write_text(str(vnc_disp))

    has_kvm = os.access("/dev/kvm", os.R_OK | os.W_OK)
    args = [
        "qemu-system-x86_64",
        *(["-enable-kvm", "-machine", "q35,accel=kvm", "-cpu", "host"] if has_kvm else ["-machine", "q35", "-cpu", "qemu64"]),
        "-smp", str(vm.get("cpus", 4)),
        "-m", str(vm.get("ramMb", 4096)),
        "-name", vm["name"],
    ]

    if vm.get("uefi", True) and Path(OVMF_CODE).exists():
        vars_p = vdir / "OVMF_VARS.4m.fd"
        if not vars_p.exists() and Path(OVMF_VARS_SRC).exists():
            shutil.copyfile(OVMF_VARS_SRC, vars_p)
        args += [
            "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF_CODE}",
            "-drive", f"if=pflash,format=raw,file={vars_p}",
        ]

    disk_p = vdir / "disk.img"
    if disk_p.exists():
        args += ["-drive", f"file={disk_p},format=raw,if=virtio,cache=writeback,discard=unmap"]

    iso_path = str(vm.get("isoPath") or "").strip()
    if iso_path and Path(iso_path).exists():
        args += ["-drive", f"if=none,id=cd0,media=cdrom,readonly=on,file={iso_path}", "-device", "ide-cd,drive=cd0,id=ide0-cd0", "-boot", "order=dc"]
    else:
        args += ["-drive", "if=none,id=cd0,media=cdrom,readonly=on", "-device", "ide-cd,drive=cd0,id=ide0-cd0"]

    net_opt = "user,id=net0"
    if int(vm.get("sshPort") or 0) > 0:
        net_opt += f",hostfwd=tcp::{int(vm['sshPort'])}-:22"
    args += ["-netdev", net_opt, "-device", "virtio-net-pci,netdev=net0"]

    shared_dir = vdir / "shared-config"
    if shared_dir.is_dir():
        args += ["-virtfs", f"local,path={shared_dir},mount_tag=tymeconfig,security_model=none"]

    args += [
        "-usb", "-device", "usb-tablet",
        "-vga", "std",
        "-vnc", f"127.0.0.1:{vnc_disp}",
        "-qmp", f"unix:{qmp_sock},server=on,wait=off",
        "-daemonize",
        "-pidfile", str(vdir / "qemu.pid"),
        "-D", str(vdir / "qemu.log"),
    ]

    res = subprocess.run(args, capture_output=True, text=True)
    if res.returncode != 0:
        (vdir / "qemu.log").write_text((res.stderr or "") + "\n" + (res.stdout or ""))
        return {"ok": False, "error": (res.stderr or res.stdout or "QEMU failed").strip()}

    return {"ok": True, "vm": get_vm_status(vm)}


def cmd_control(action: str, req: dict) -> dict:
    vms = load_registry()
    vm = find_vm(vms, str(req.get("id", "")))
    if not vm:
        return {"ok": False, "error": "VM not found"}
    vdir = INSTANCES_DIR / vm["id"]
    qmp = vdir / "qmp.sock"
    pid = read_pid_file(vdir / "qemu.pid")
    if action == "pause":
        qmp_cmd(qmp, "stop")
    elif action == "resume":
        qmp_cmd(qmp, "cont")
    elif action == "reboot":
        qmp_cmd(qmp, "system_reset")
    elif action == "shutdown":
        qmp_cmd(qmp, "system_powerdown")
    elif action == "stop":
        qmp_cmd(qmp, "quit")
        for _ in range(10):
            if not pid_alive(pid):
                break
            time.sleep(0.05)
        if pid_alive(pid):
            os.kill(pid, signal.SIGTERM)
            for _ in range(10):
                if not pid_alive(pid):
                    break
                time.sleep(0.05)
    elif action == "kill":
        if pid_alive(pid):
            os.kill(pid, signal.SIGKILL)
            time.sleep(0.05)
    return {"ok": True, "vm": get_vm_status(vm)}


def cmd_iso(action: str, req: dict) -> dict:
    vms = load_registry()
    vm = find_vm(vms, str(req.get("id", "")))
    if not vm:
        return {"ok": False, "error": "VM not found"}
    vdir = INSTANCES_DIR / vm["id"]
    iso_path = "" if action == "eject-iso" else str(req.get("isoPath") or "").strip()
    if action == "mount-iso" and (not iso_path or not Path(iso_path).exists()):
        return {"ok": False, "error": f"ISO not found: {iso_path}"}
    vm["isoPath"] = iso_path
    save_registry(vms)

    pid = read_pid_file(vdir / "qemu.pid")
    if pid_alive(pid):
        qmp = vdir / "qmp.sock"
        if iso_path:
            qmp_cmd(qmp, "blockdev-change-medium", {"id": "ide0-cd0", "filename": iso_path, "format": "raw"})
        else:
            qmp_cmd(qmp, "eject", {"id": "ide0-cd0", "force": True})
    return {"ok": True, "vm": get_vm_status(vm)}


def cmd_delete(req: dict) -> dict:
    vms = load_registry()
    vid = str(req.get("id", ""))
    vm = find_vm(vms, vid)
    if not vm:
        return {"ok": False, "error": "VM not found"}
    cmd_control("kill", {"id": vid})
    vdir = INSTANCES_DIR / vid
    if vdir.exists():
        shutil.rmtree(vdir, ignore_errors=True)
    vms = [v for v in vms if v.get("id") != vid]
    save_registry(vms)
    return {"ok": True}


def main() -> None:
    if len(sys.argv) < 2:
        print(json.dumps({"ok": False, "error": "Missing command"}))
        return
    cmd = sys.argv[1]
    req: Dict[str, Any] = {}
    if len(sys.argv) > 2:
        try:
            raw_arg = sys.stdin.readline() if sys.argv[2] == "-" else sys.argv[2]
            req = json.loads(raw_arg)
        except Exception as exc:
            print(json.dumps({"ok": False, "error": f"Bad JSON: {exc}"}))
            return

    dispatch = {
        "list": lambda: cmd_list(),
        "create-qemu": lambda: cmd_create_qemu(req),
        "create-secret-hypr": lambda: cmd_create_secret_hypr(req),
        "copy-arch": lambda: cmd_copy_arch(req),
        "clone-reflink": lambda: cmd_clone_reflink(req),
        "start": lambda: cmd_start(req),
        "pause": lambda: cmd_control("pause", req),
        "resume": lambda: cmd_control("resume", req),
        "reboot": lambda: cmd_control("reboot", req),
        "shutdown": lambda: cmd_control("shutdown", req),
        "stop": lambda: cmd_control("stop", req),
        "kill": lambda: cmd_control("kill", req),
        "mount-iso": lambda: cmd_iso("mount-iso", req),
        "eject-iso": lambda: cmd_iso("eject-iso", req),
        "delete": lambda: cmd_delete(req),
    }
    fn = dispatch.get(cmd)
    if not fn:
        print(json.dumps({"ok": False, "error": f"Unknown command: {cmd}"}))
        return
    print(json.dumps(fn()))


if __name__ == "__main__":
    main()
