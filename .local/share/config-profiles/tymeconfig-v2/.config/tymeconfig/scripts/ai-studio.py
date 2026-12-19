#!/usr/bin/env python3
"""Backend engine for the Quickshell AI Studio (Original Numpy Neural LM + Train + Chat)."""

import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

import numpy as np

try:
    import requests
except ImportError:
    requests = None

AI_ROOT = Path.home() / ".local" / "share" / "tyme-ai"
MODELS_DIR = AI_ROOT / "models"
STATE_PATH = AI_ROOT / "state.json"
DEFAULT_SEP = "<sep>"

BOS_TOK = "<bos>"
EOS_TOK = "<eos>"
UNK_TOK = "<unk>"

STARTER_ENTRIES = [
    ("hello", "Yo what's good, what are we building or breaking today? 💀", 1.5, "seed"),
    ("who are you", "Just your local Tyme AI homie living inside the dashboard 😭 Ask me tech stuff or train me in [Train].", 1.5, "seed"),
    ("what can you do", "I train my own neural weights from our <sep> database, learn from Good/Okay/Bad ratings, and run terminal commands when you allow it.", 1.5, "seed"),
]

SAMPLE_PROMPTS = [
    "hello",
    "who are you",
    "it broke",
    "what is my disk usage?",
    "how do i reload hyprland",
    "what can you do",
    "do you know everything",
]


def sanitize_name(raw: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9._-]+", "-", (raw or "").strip()).strip("-.")
    return cleaned[:48]


def ensure_root() -> None:
    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    if not any(MODELS_DIR.iterdir()):
        create_model_files("starter", seed=True)
        save_state({"active_model": "starter"})
    elif not STATE_PATH.exists():
        first = sorted([p.name for p in MODELS_DIR.iterdir() if p.is_dir()])[0]
        save_state({"active_model": first})


def load_state() -> dict:
    if STATE_PATH.exists():
        try:
            return json.loads(STATE_PATH.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {"active_model": "starter"}


def save_state(state: dict) -> None:
    AI_ROOT.mkdir(parents=True, exist_ok=True)
    STATE_PATH.write_text(json.dumps(state, indent=2), encoding="utf-8")


def model_dir(name: str) -> Path:
    return MODELS_DIR / sanitize_name(name)


def load_meta(name: str) -> dict:
    p = model_dir(name) / "meta.json"
    if p.exists():
        try:
            return json.loads(p.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {
        "name": name,
        "created_at": int(time.time()),
        "base_engine": "scratch",
        "allow_terminal": False,
        "sep": DEFAULT_SEP,
        "system_prompt": "",
        "stats": {"good": 0, "okay": 0, "bad": 0, "skip": 0},
        "nn": {"vocab_size": 0, "loss": 0.0, "steps": 0},
    }


def save_meta(name: str, meta: dict) -> None:
    d = model_dir(name)
    d.mkdir(parents=True, exist_ok=True)
    (d / "meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")


def esc_field(text: str) -> str:
    return (text or "").replace("\r", "").replace("\n", "\\n")


def unesc_field(text: str) -> str:
    return (text or "").replace("\\n", "\n")


def load_db(name: str) -> list:
    meta = load_meta(name)
    sep = meta.get("sep") or DEFAULT_SEP
    db_file = model_dir(name) / "database.txt"
    if not db_file.exists():
        return []
    entries = []
    for line in db_file.read_text(encoding="utf-8", errors="ignore").splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        parts = line.split(sep)
        if len(parts) < 2:
            continue
        prompt = unesc_field(parts[0].strip())
        response = unesc_field(parts[1].strip())
        try:
            weight = float(parts[2].strip()) if len(parts) > 2 else 1.0
        except ValueError:
            weight = 1.0
        source = parts[3].strip() if len(parts) > 3 else "user"
        entries.append({
            "prompt": prompt,
            "response": response,
            "weight": round(weight, 3),
            "source": source,
        })
    return entries


def save_db(name: str, entries: list) -> None:
    meta = load_meta(name)
    sep = meta.get("sep") or DEFAULT_SEP
    db_file = model_dir(name) / "database.txt"
    lines = [
        f"# Tyme AI Database (separator: {sep})",
        f"# Format: prompt {sep} response {sep} weight {sep} source",
    ]
    for e in entries:
        p = esc_field(e.get("prompt", "")).replace(sep, " ")
        r = esc_field(e.get("response", "")).replace(sep, " ")
        w = round(float(e.get("weight", 1.0)), 3)
        s = str(e.get("source", "user")).replace(sep, " ")
        lines.append(f"{p} {sep} {r} {sep} {w} {sep} {s}")
    db_file.write_text("\n".join(lines) + "\n", encoding="utf-8")


def load_chat(name: str) -> list:
    p = model_dir(name) / "chat_history.json"
    if p.exists():
        try:
            data = json.loads(p.read_text(encoding="utf-8"))
            if isinstance(data, list):
                return data
        except Exception:
            pass
    return []


def save_chat(name: str, history: list) -> None:
    p = model_dir(name) / "chat_history.json"
    p.write_text(json.dumps(history[-100:], indent=2), encoding="utf-8")


def create_model_files(name: str, seed: bool = False) -> None:
    d = model_dir(name)
    d.mkdir(parents=True, exist_ok=True)
    save_meta(name, {
        "name": name,
        "created_at": int(time.time()),
        "base_engine": "scratch",
        "allow_terminal": False,
        "sep": DEFAULT_SEP,
        "system_prompt": "",
        "stats": {"good": 0, "okay": 0, "bad": 0, "skip": 0},
        "nn": {"vocab_size": 0, "loss": 0.0, "steps": 0},
    })
    entries = []
    if seed:
        for p, r, w, s in STARTER_ENTRIES:
            entries.append({"prompt": p, "response": r, "weight": w, "source": s})
    save_db(name, entries)
    save_chat(name, [])
    if entries:
        train_neural_lm(name)


# -------------------- ORIGINAL NUMPY NEURAL LANGUAGE MODEL --------------------

TOKEN_RE = re.compile(r"[a-zA-Z0-9_'/\-]+|[\U0001F300-\U0001FAFF]|[^\s\w]")


def tokenize_text(text: str) -> list:
    return TOKEN_RE.findall((text or "").replace("\\n", " \n ").strip())


def detokenize(tokens: list) -> str:
    out = []
    no_space_before = {".", ",", "!", "?", ":", ";", ")", "]", "}", "'"}
    no_space_after = {"(", "[", "{"}
    for tok in tokens:
        if tok in (BOS_TOK, EOS_TOK, UNK_TOK):
            continue
        if not out:
            out.append(tok)
        elif tok in no_space_before or out[-1] in no_space_after:
            out[-1] = out[-1] + tok
        else:
            out.append(" " + tok)
    return "".join(out).strip()


def train_neural_lm(name: str, epochs: int = 120, dim: int = 80, lr: float = 0.09) -> dict:
    """Train a prompt-conditioned trigram neural LM from scratch in numpy with momentum."""
    entries = [e for e in load_db(name) if float(e.get("weight", 1.0)) > 0.0]
    d = model_dir(name)
    w_path = d / "weights.npz"
    v_path = d / "vocab.json"

    if not entries:
        if w_path.exists():
            w_path.unlink()
        if v_path.exists():
            v_path.unlink()
        meta = load_meta(name)
        meta["nn"] = {"vocab_size": 0, "loss": 0.0, "steps": 0}
        save_meta(name, meta)
        return meta["nn"]

    vocab_list = [BOS_TOK, EOS_TOK, UNK_TOK]
    seen = set(vocab_list)
    samples = []
    for e in entries:
        p_toks = [t.lower() for t in tokenize_text(e["prompt"])]
        r_toks = tokenize_text(e["response"])
        if not r_toks:
            continue
        for t in p_toks + r_toks:
            if t not in seen:
                seen.add(t)
                vocab_list.append(t)
        samples.append((p_toks, r_toks, min(3.0, max(0.2, float(e.get("weight", 1.0))))))

    if not samples:
        return {"vocab_size": 0, "loss": 0.0, "steps": 0}

    stoi = {t: i for i, t in enumerate(vocab_list)}
    V = len(vocab_list)
    rng = np.random.default_rng(42)

    E = rng.normal(0, 0.12, size=(V, dim)).astype(np.float32)
    W_p = rng.normal(0, 0.18, size=(V, dim)).astype(np.float32)
    W1 = rng.normal(0, 0.12, size=(dim, dim)).astype(np.float32)
    W2 = rng.normal(0, 0.12, size=(dim, dim)).astype(np.float32)
    b_h = np.zeros(dim, dtype=np.float32)
    W_out = rng.normal(0, 0.12, size=(dim, V)).astype(np.float32)
    b_out = np.zeros(V, dtype=np.float32)

    mE = np.zeros_like(E)
    mWp = np.zeros_like(W_p)
    mW1 = np.zeros_like(W1)
    mW2 = np.zeros_like(W2)
    mbh = np.zeros_like(b_h)
    mWo = np.zeros_like(W_out)
    mbo = np.zeros_like(b_out)
    mom = 0.75

    bos_id = stoi[BOS_TOK]
    eos_id = stoi[EOS_TOK]

    # Build training transitions: (prompt_ids, t_prev2, t_prev1, target_id, weight)
    transitions = []
    for p_toks, r_toks, w in samples:
        p_ids = [stoi.get(t, 2) for t in p_toks] or [bos_id]
        seq = [bos_id, bos_id] + [stoi.get(t, 2) for t in r_toks] + [eos_id]
        for i in range(2, len(seq)):
            transitions.append((p_ids, seq[i - 2], seq[i - 1], seq[i], w))

    total_loss = 0.0
    steps = 0
    for ep in range(epochs):
        rng.shuffle(transitions)
        ep_loss = 0.0
        cur_lr = lr * (0.97 ** ep)
        for p_ids, t2, t1, tgt, w in transitions:
            p_vec = W_p[p_ids].mean(axis=0)
            pre = p_vec + E[t1] @ W1 + E[t2] @ W2 + b_h
            h = np.tanh(pre)
            logits = h @ W_out + b_out
            logits -= logits.max()
            exp_l = np.exp(logits)
            probs = exp_l / exp_l.sum()

            loss = -np.log(max(1e-7, float(probs[tgt]))) * w
            ep_loss += loss
            steps += 1

            # Backprop with momentum
            d_logits = probs
            d_logits[tgt] -= 1.0
            d_logits *= (cur_lr * w)

            mWo = mom * mWo + np.outer(h, d_logits)
            mbo = mom * mbo + d_logits
            W_out -= mWo
            b_out -= mbo

            d_h = d_logits @ W_out.T
            d_pre = d_h * (1.0 - h * h)

            mbh = mom * mbh + d_pre
            mW1 = mom * mW1 + np.outer(E[t1], d_pre)
            mW2 = mom * mW2 + np.outer(E[t2], d_pre)
            b_h -= mbh
            W1 -= mW1
            W2 -= mW2

            gE1 = d_pre @ W1.T
            gE2 = d_pre @ W2.T
            mE[t1] = mom * mE[t1] + gE1
            mE[t2] = mom * mE[t2] + gE2
            E[t1] -= mE[t1]
            E[t2] -= mE[t2]

            gp = (d_pre * 1.4) / len(p_ids)
            mWp[p_ids] = mom * mWp[p_ids] + gp
            W_p[p_ids] -= mWp[p_ids]

        total_loss = ep_loss / max(1, len(transitions))

    np.savez(w_path, E=E, W_p=W_p, W1=W1, W2=W2, b_h=b_h, W_out=W_out, b_out=b_out)
    v_path.write_text(json.dumps({"vocab": vocab_list}), encoding="utf-8")

    nn_info = {"vocab_size": V, "loss": round(float(total_loss), 4), "steps": steps}
    meta = load_meta(name)
    meta["nn"] = nn_info
    save_meta(name, meta)
    return nn_info


def generate_from_scratch_nn(name: str, prompt: str, max_tokens: int = 44, temp: float = 0.42) -> str:
    d = model_dir(name)
    w_path = d / "weights.npz"
    v_path = d / "vocab.json"
    if not w_path.exists() or not v_path.exists():
        return ""

    try:
        vocab_list = json.loads(v_path.read_text(encoding="utf-8"))["vocab"]
        weights = np.load(w_path)
    except Exception:
        return ""

    stoi = {t: i for i, t in enumerate(vocab_list)}
    E = weights["E"]
    W_p = weights["W_p"]
    W1 = weights["W1"]
    W2 = weights["W2"]
    b_h = weights["b_h"]
    W_out = weights["W_out"]
    b_out = weights["b_out"]

    bos_id = stoi.get(BOS_TOK, 0)
    eos_id = stoi.get(EOS_TOK, 1)
    unk_id = stoi.get(UNK_TOK, 2)

    p_toks = [t.lower() for t in tokenize_text(prompt)]
    p_ids = [stoi.get(t, unk_id) for t in p_toks]
    p_ids = [i for i in p_ids if i != unk_id] or [bos_id]
    p_vec = W_p[p_ids].mean(axis=0)

    t2, t1 = bos_id, bos_id
    out_tokens = []
    rng = np.random.default_rng()

    for step in range(max_tokens):
        h = np.tanh(p_vec + E[t1] @ W1 + E[t2] @ W2 + b_h)
        logits = (h @ W_out + b_out) / max(0.2, temp)
        logits[bos_id] = -1e9
        logits[unk_id] = -1e9
        if step < 3:
            logits[eos_id] = -1e9
        # Slight repetition penalty on recent tokens
        for prev in out_tokens[-4:]:
            pid = stoi.get(prev)
            if pid is not None:
                logits[pid] -= 1.2

        # Top-k sampling (k=4)
        k = min(4, len(logits))
        top_idx = np.argpartition(logits, -k)[-k:]
        top_l = logits[top_idx]
        top_l -= top_l.max()
        probs = np.exp(top_l)
        probs /= probs.sum()

        nxt = int(rng.choice(top_idx, p=probs))
        if nxt == eos_id:
            break
        out_tokens.append(vocab_list[nxt])
        t2, t1 = t1, nxt

    return detokenize(out_tokens)


# -------------------- OLLAMA + TERMINAL + CHAT ORCHESTRATION --------------------

def list_ollama_models() -> list:
    if requests is None:
        return []
    try:
        resp = requests.get("http://127.0.0.1:11434/api/tags", timeout=0.6)
        if resp.status_code == 200:
            data = resp.json()
            return [m.get("name", "") for m in data.get("models", []) if m.get("name")]
    except Exception:
        pass
    return []


def detect_terminal_command(message: str) -> str:
    msg = message.strip()
    low = msg.lower()
    for prefix in ("/sh ", "/run ", "run: ", "run ", "exec: ", "exec ", "cmd: ", "terminal: "):
        if low.startswith(prefix):
            return msg[len(prefix):].strip()
    patterns = [
        (r"\b(disk|storage|df)\b", "df -h"),
        (r"\b(memory|ram|free)\b", "free -h"),
        (r"\b(uptime|how long)\b", "uptime"),
        (r"\b(who am i|whoami|current user)\b", "whoami"),
        (r"\b(kernel|uname|os version|system info)\b", "uname -a"),
        (r"\b(list files|ls|show files|directory)\b", "ls -la"),
        (r"\b(git status)\b", "git status -s"),
        (r"\b(processes|top cpu|ps)\b", "ps -eo pid,comm,%cpu,%mem --sort=-%cpu | head -n 10"),
        (r"\b(ip address|network|ip addr)\b", "ip -brief addr"),
    ]
    for pat, cmd in patterns:
        if re.search(pat, low):
            return cmd
    return ""


def run_terminal_command(cmd: str) -> dict:
    try:
        proc = subprocess.run(
            ["bash", "-lc", cmd],
            capture_output=True,
            text=True,
            timeout=10,
            cwd=str(Path.home()),
        )
        stdout = (proc.stdout or "").strip()
        stderr = (proc.stderr or "").strip()
        if len(stdout) > 2500:
            stdout = stdout[:2500] + "\n... (truncated)"
        if len(stderr) > 1000:
            stderr = stderr[:1000] + "\n... (truncated)"
        return {"command": cmd, "exit_code": proc.returncode, "stdout": stdout, "stderr": stderr}
    except subprocess.TimeoutExpired:
        return {"command": cmd, "exit_code": 124, "stdout": "", "stderr": "Command timed out (10s)"}
    except Exception as exc:
        return {"command": cmd, "exit_code": 1, "stdout": "", "stderr": str(exc)}


def query_ollama(model_tag: str, prompt: str, db_context: list, allow_terminal: bool, system_prompt: str = "") -> str:
    if requests is None:
        return ""
    ctx_lines = [f"- User: {e['prompt']} -> Assistant: {e['response']}" for e in db_context[:5] if e.get("weight", 1) > 0]
    sys_prompt = system_prompt.strip() or "You are a concise, helpful local AI assistant in the user's Linux desktop dashboard."
    if ctx_lines:
        sys_prompt += "\nLearned knowledge from database:\n" + "\n".join(ctx_lines)
    if allow_terminal:
        sys_prompt += "\nTerminal Access is ENABLED. If running a bash command is needed, include <<CMD>>command_here<</CMD>> on its own line."
    else:
        sys_prompt += "\nTerminal Access is DISABLED. Do not claim to execute commands."
    try:
        resp = requests.post(
            "http://127.0.0.1:11434/api/generate",
            json={"model": model_tag, "system": sys_prompt, "prompt": prompt, "stream": False},
            timeout=25,
        )
        if resp.status_code == 200:
            return (resp.json().get("response") or "").strip()
    except Exception:
        pass
    return ""


def generate_reply(name: str, message: str) -> dict:
    meta = load_meta(name)
    entries = load_db(name)
    allow_terminal = bool(meta.get("allow_terminal", False))
    base_engine = meta.get("base_engine", "scratch")
    terminal_runs = []

    if base_engine.startswith("ollama:"):
        tag = base_engine.split(":", 1)[1]
        raw_reply = query_ollama(tag, message, entries[:5], allow_terminal, meta.get("system_prompt", ""))
        if raw_reply:
            if allow_terminal:
                for c in re.findall(r"<<CMD>>(.*?)<</CMD>>", raw_reply, flags=re.DOTALL)[:2]:
                    if c.strip():
                        terminal_runs.append(run_terminal_command(c.strip()))
                raw_reply = re.sub(r"<<CMD>>.*?<</CMD>>", "", raw_reply, flags=re.DOTALL).strip()
            return {"reply": raw_reply or "Done.", "terminal_runs": terminal_runs, "engine": base_engine}

    cmd = detect_terminal_command(message)
    if cmd:
        if allow_terminal:
            res = run_terminal_command(cmd)
            terminal_runs.append(res)
            reply = f"Executed `{cmd}`:" if res["exit_code"] == 0 else f"Command `{cmd}` exited with code {res['exit_code']}."
            return {"reply": reply, "terminal_runs": terminal_runs, "engine": "scratch-nn+terminal"}
        return {
            "reply": f"Terminal Access is OFF for '{name}'. Enable 'Allow Terminal Access' in [Train] to run `{cmd}`.",
            "terminal_runs": [],
            "engine": "scratch-nn",
        }

    # Generate from our original numpy neural LM
    nn_reply = generate_from_scratch_nn(name, message)
    if nn_reply:
        return {"reply": nn_reply, "terminal_runs": [], "engine": "scratch-nn"}

    return {
        "reply": f"[{name}] Scratch neural model has 0 trained weights yet. Add entries in [Train] -> Add to Database to train it!",
        "terminal_runs": [],
        "engine": "scratch-nn",
    }


def list_models_payload() -> dict:
    ensure_root()
    state = load_state()
    active = state.get("active_model", "")
    models = []
    for p in sorted(MODELS_DIR.iterdir(), key=lambda x: x.name.lower()):
        if not p.is_dir():
            continue
        m = load_meta(p.name)
        db = load_db(p.name)
        models.append({
            "name": p.name,
            "base_engine": m.get("base_engine", "scratch"),
            "allow_terminal": bool(m.get("allow_terminal", False)),
            "sep": m.get("sep", DEFAULT_SEP),
            "system_prompt": m.get("system_prompt", ""),
            "nn": m.get("nn", {"vocab_size": 0, "loss": 0.0, "steps": 0}),
            "db_count": len(db),
            "stats": m.get("stats", {"good": 0, "okay": 0, "bad": 0, "skip": 0}),
            "db_path": str(p / "database.txt"),
        })
    if models and active not in [x["name"] for x in models]:
        active = models[0]["name"]
        save_state({"active_model": active})
    return {"ok": True, "active_model": active, "models": models, "ollama_models": list_ollama_models()}


def main() -> None:
    ensure_root()
    args = sys.argv[1:]
    cmd = args[0] if args else "list-models"

    if cmd == "list-models":
        res = list_models_payload()
    elif cmd == "select-model":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        if not model_dir(name).is_dir():
            res = {"ok": False, "error": f"Model '{name}' not found"}
        else:
            save_state({"active_model": name})
            res = list_models_payload()
    elif cmd == "create-scratch":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        if not name:
            res = {"ok": False, "error": "Enter a model name"}
        elif model_dir(name).exists():
            res = {"ok": False, "error": f"Model '{name}' already exists"}
        else:
            create_model_files(name, seed=False)
            save_state({"active_model": name})
            res = list_models_payload()
    elif cmd == "copy-model":
        src = sanitize_name(args[1] if len(args) > 1 else "")
        dst = sanitize_name(args[2] if len(args) > 2 else "")
        if not src or not model_dir(src).is_dir():
            res = {"ok": False, "error": "Source model not found"}
        elif not dst:
            res = {"ok": False, "error": "Enter a name for the copied model"}
        elif model_dir(dst).exists():
            res = {"ok": False, "error": f"Model '{dst}' already exists"}
        else:
            shutil.copytree(model_dir(src), model_dir(dst))
            m = load_meta(dst)
            m["name"] = dst
            m["created_at"] = int(time.time())
            save_meta(dst, m)
            save_state({"active_model": dst})
            res = list_models_payload()
    elif cmd == "delete-model":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        if not model_dir(name).is_dir():
            res = {"ok": False, "error": "Model not found"}
        else:
            shutil.rmtree(model_dir(name))
            ensure_root()
            res = list_models_payload()
    elif cmd == "set-config":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        payload = json.loads(args[2]) if len(args) > 2 else {}
        if not model_dir(name).is_dir():
            res = {"ok": False, "error": "Model not found"}
        else:
            m = load_meta(name)
            if "allow_terminal" in payload:
                m["allow_terminal"] = bool(payload["allow_terminal"])
            if "base_engine" in payload:
                m["base_engine"] = str(payload["base_engine"])
            if "system_prompt" in payload:
                m["system_prompt"] = str(payload["system_prompt"])
            if "sep" in payload and str(payload["sep"]).strip():
                old_entries = load_db(name)
                m["sep"] = str(payload["sep"]).strip()
                save_meta(name, m)
                save_db(name, old_entries)
            else:
                save_meta(name, m)
            res = list_models_payload()
    elif cmd == "get-db":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        meta = load_meta(name)
        res = {"ok": True, "name": name, "sep": meta.get("sep", DEFAULT_SEP), "db_path": str(model_dir(name) / "database.txt"), "entries": load_db(name)}
    elif cmd == "add-db":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        payload = json.loads(args[2]) if len(args) > 2 else {}
        prompt = str(payload.get("prompt") or "").strip()
        response = str(payload.get("response") or "").strip()
        weight = float(payload.get("weight", 1.0))
        if not prompt or not response:
            res = {"ok": False, "error": "Prompt and response are required"}
        else:
            entries = load_db(name)
            entries.append({"prompt": prompt, "response": response, "weight": weight, "source": "manual"})
            save_db(name, entries)
            nn_info = train_neural_lm(name)
            res = {"ok": True, "entries": entries, "count": len(entries), "nn": nn_info}
    elif cmd == "remove-db":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        idx = int(args[2]) if len(args) > 2 else -1
        entries = load_db(name)
        if 0 <= idx < len(entries):
            entries.pop(idx)
            save_db(name, entries)
            nn_info = train_neural_lm(name)
            res = {"ok": True, "entries": entries, "count": len(entries), "nn": nn_info}
        else:
            res = {"ok": False, "error": "Invalid entry index"}
    elif cmd == "train-sample":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        custom_prompt = (args[2] if len(args) > 2 else "").strip()
        entries = load_db(name)
        if not custom_prompt:
            if entries:
                custom_prompt = entries[int(time.time() * 10) % len(entries)]["prompt"]
            else:
                custom_prompt = SAMPLE_PROMPTS[int(time.time() * 10) % len(SAMPLE_PROMPTS)]
        gen = generate_reply(name, custom_prompt)
        res = {"ok": True, "prompt": custom_prompt, "response": gen["reply"], "terminal_runs": gen.get("terminal_runs", [])}
    elif cmd == "rate":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        payload = json.loads(args[2]) if len(args) > 2 else {}
        prompt = str(payload.get("prompt") or "").strip()
        response = str(payload.get("response") or "").strip()
        rating = str(payload.get("rating") or "skip").lower()

        meta = load_meta(name)
        stats = meta.setdefault("stats", {"good": 0, "okay": 0, "bad": 0, "skip": 0})
        if rating in stats:
            stats[rating] = int(stats.get(rating, 0)) + 1
        save_meta(name, meta)

        if rating != "skip" and prompt and response:
            delta = {"good": 1.0, "okay": 0.4, "bad": -0.8}.get(rating, 0.0)
            entries = load_db(name)
            matched = False
            for e in entries:
                if e["prompt"].strip().lower() == prompt.lower() and e["response"].strip() == response:
                    e["weight"] = round(float(e.get("weight", 1.0)) + delta, 3)
                    matched = True
                    break
            if not matched:
                entries.append({"prompt": prompt, "response": response, "weight": round(1.0 + delta if rating != "bad" else -0.8, 3), "source": f"train:{rating}"})
            save_db(name, entries)
            train_neural_lm(name)

        res = {"ok": True, "rating": rating, "stats": stats}
    elif cmd == "retrain":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        res = {"ok": True, "nn": train_neural_lm(name)}
    elif cmd == "get-chat":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        res = {"ok": True, "history": load_chat(name)}
    elif cmd == "chat":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        message = (args[2] if len(args) > 2 else "").strip()
        if not message:
            res = {"ok": False, "error": "Empty message"}
        else:
            history = load_chat(name)
            history.append({"role": "user", "text": message, "ts": int(time.time())})
            gen = generate_reply(name, message)
            history.append({"role": "assistant", "text": gen["reply"], "terminal_runs": gen.get("terminal_runs", []), "engine": gen.get("engine", "scratch-nn"), "ts": int(time.time())})
            save_chat(name, history)
            res = {"ok": True, "history": history}
    elif cmd == "clear-chat":
        name = sanitize_name(args[1] if len(args) > 1 else "")
        save_chat(name, [])
        res = {"ok": True, "history": []}
    else:
        res = {"ok": False, "error": f"Unknown command: {cmd}"}

    print(json.dumps(res))


if __name__ == "__main__":
    main()
