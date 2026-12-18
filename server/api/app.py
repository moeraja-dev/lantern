"""Lantern support API: AI assistant, support tickets and branded emails."""
import html
import json
import os
import secrets
import smtplib
import sqlite3
import threading
import time
from collections import defaultdict, deque
from datetime import datetime, timezone
from email.message import EmailMessage
from email.utils import make_msgid
from pathlib import Path

import httpx
from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, RedirectResponse
from fastapi.security import HTTPBasic, HTTPBasicCredentials
from pydantic import BaseModel, Field

HERE = Path(__file__).parent
DB_PATH = os.environ.get("LANTERN_DB", "/data/lantern.db")
SUPPORT_EMAIL = os.environ.get("SUPPORT_EMAIL", "paylantern@gmail.com")
GMAIL_APP_PASSWORD = os.environ.get("GMAIL_APP_PASSWORD", "")
ANTHROPIC_KEY = os.environ.get("ANTHROPIC_API_KEY", "")
ADMIN_PASSWORD = os.environ.get("ADMIN_PASSWORD", "")
MODEL = os.environ.get("LANTERN_MODEL", "claude-haiku-5-5")
SMTP_HOST = os.environ.get("SMTP_HOST", "smtp.gmail.com")
SMTP_PORT = int(os.environ.get("SMTP_PORT", "587"))
KNOWLEDGE = (HERE / "knowledge.md").read_text()

app = FastAPI(title="Lantern API", docs_url=None, redoc_url=None)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["GET", "POST"], allow_headers=["*"])

# ---------- database ----------
_db_lock = threading.Lock()


def db():
    con = sqlite3.connect(DB_PATH)
    con.row_factory = sqlite3.Row
    return con


def init_db():
    Path(DB_PATH).parent.mkdir(parents=True, exist_ok=True)
    with _db_lock, db() as con:
        con.executescript(
            """
            create table if not exists tickets(
              id text primary key, token text not null, name text, email text not null,
              subject text, status text default 'open', source text, created text, updated text);
            create table if not exists messages(
              id integer primary key autoincrement, ticket_id text not null, author text,
              body text, created text);
            """
        )


init_db()


def now_iso():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def nice_time(iso):
    return datetime.fromisoformat(iso).strftime("%d %b %Y, %H:%M UTC")


def new_ticket_id(con):
    while True:
        tid = "LNT-" + str(secrets.randbelow(90000) + 10000)
        if not con.execute("select 1 from tickets where id=?", (tid,)).fetchone():
            return tid


# ---------- rate limiting ----------
_hits = defaultdict(deque)


def limit(request: Request, key: str, per_minute: int):
    ip = request.headers.get("x-forwarded-for", request.client.host if request.client else "?").split(",")[0].strip()
    q = _hits[(key, ip)]
    t = time.time()
    while q and t - q[0] > 60:
        q.popleft()
    if len(q) >= per_minute:
        raise HTTPException(429, "Too many requests. Please wait a minute.")
    q.append(t)


# ---------- email ----------
def render(template, **values):
    text = (HERE / "templates" / template).read_text()
    for k, v in values.items():
        text = text.replace("{{" + k + "}}", html.escape(str(v)))
    return text


def send_email(to, subject, html_body, plain, reply_to=None, cc_support=False):
    if not GMAIL_APP_PASSWORD:
        print("[email skipped: no app password]", to, subject)
        return False
    msg = EmailMessage()
    msg["From"] = f"Lantern Support <{SUPPORT_EMAIL}>"
    msg["To"] = to
    if cc_support:
        msg["Bcc"] = SUPPORT_EMAIL
    if reply_to:
        msg["Reply-To"] = reply_to
    msg["Subject"] = subject
    msg["Message-ID"] = make_msgid(domain="lantern")
    msg.set_content(plain)
    msg.add_alternative(html_body, subtype="html")
    try:
        with smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=20) as s:
            s.starttls()
            s.login(SUPPORT_EMAIL, GMAIL_APP_PASSWORD)
            s.send_message(msg)
        return True
    except Exception as e:  # keep the API up even if email fails
        print("[email error]", e)
        return False


def create_ticket(name, email, subject, message, source):
    name = (name or "there").strip()[:80]
    with _db_lock, db() as con:
        tid = new_ticket_id(con)
        token = secrets.token_urlsafe(18)
        ts = now_iso()
        con.execute(
            "insert into tickets(id,token,name,email,subject,source,created,updated) values(?,?,?,?,?,?,?,?)",
            (tid, token, name, email, subject, source, ts, ts),
        )
        con.execute("insert into messages(ticket_id,author,body,created) values(?,?,?,?)", (tid, "customer", message, ts))
    first = name.split(" ")[0]
    send_email(
        email,
        f"[{tid}] We've got your request: {subject}",
        render("ticket_received.html", name=first, ticket_id=tid, subject=subject, opened=nice_time(ts), message=message),
        f"Hi {first},\n\nThanks for getting in touch. A real person will reply, usually within one working day.\n\n"
        f"Ticket: {tid}\nSubject: {subject}\n\nWhat you told us:\n{message}\n\n"
        f"Reply to this email to add more. Keep {tid} in the subject.\n\nLantern Support",
    )
    send_email(
        SUPPORT_EMAIL,
        f"[{tid}] New ticket from {name}: {subject}",
        f"<p><b>{html.escape(tid)}</b> from {html.escape(name)} &lt;{html.escape(email)}&gt; via {html.escape(source)}</p>"
        f"<p style='white-space:pre-wrap'>{html.escape(message)}</p>",
        f"{tid} from {name} <{email}> via {source}\n\n{message}",
        reply_to=email,
    )
    return tid, token


# ---------- models ----------
class TicketIn(BaseModel):
    name: str = Field("", max_length=80)
    email: str = Field(..., max_length=200)
    subject: str = Field(..., min_length=2, max_length=150)
    message: str = Field(..., min_length=5, max_length=4000)
    source: str = Field("app", max_length=30)
    website: str = ""  # honeypot: real users never fill this


class ChatMsg(BaseModel):
    role: str
    content: str = Field(..., max_length=4000)


class ChatIn(BaseModel):
    messages: list[ChatMsg] = Field(..., min_length=1, max_length=30)
    name: str = Field("", max_length=80)
    email: str = Field("", max_length=200)


# ---------- routes ----------
@app.get("/health")
def health():
    return {"ok": True, "email": bool(GMAIL_APP_PASSWORD), "ai": bool(ANTHROPIC_KEY)}


@app.post("/v1/tickets")
def post_ticket(t: TicketIn, request: Request):
    limit(request, "ticket", 5)
    if t.website:
        raise HTTPException(400, "Rejected")
    if "@" not in t.email or "." not in t.email.split("@")[-1]:
        raise HTTPException(400, "Please enter a valid email address.")
    tid, token = create_ticket(t.name, t.email.strip(), t.subject.strip(), t.message.strip(), t.source)
    return {"ticket_id": tid, "token": token}


@app.get("/v1/tickets/{tid}")
def get_ticket(tid: str, token: str):
    with db() as con:
        row = con.execute("select * from tickets where id=?", (tid,)).fetchone()
        if not row or not secrets.compare_digest(row["token"], token):
            raise HTTPException(404, "Ticket not found")
        msgs = con.execute("select author,body,created from messages where ticket_id=? order by id", (tid,)).fetchall()
    return {"ticket_id": tid, "subject": row["subject"], "status": row["status"], "created": row["created"],
            "messages": [dict(m) for m in msgs]}


SYSTEM = f"""You are the Lantern assistant inside the Lantern app. Lantern lets people pay with Solana when there's no internet.

Use ONLY the facts below about Lantern. If you don't know something, say so plainly and offer to open a support ticket.

How to talk:
- Friendly, short, plain English. Like a helpful person, not a robot. No jargon unless the user uses it.
- For step-by-step help (like setting up an authenticator app), give one or two steps at a time and check in.
- Never ask for or accept passwords, login codes, recovery phrases or private keys. If a user shares one, tell them to change it.
- No investment or tax advice.
- If the user wants a human, has a problem you can't solve, reports a bug or a lost payment, offer to open a support ticket. You need their name, email and a short description. Once you have them and they agree, call the create_support_ticket tool. Then tell them the ticket number and that a confirmation email is on its way.

LANTERN FACTS:
{KNOWLEDGE}
"""

TOOLS = [{
    "name": "create_support_ticket",
    "description": "Open a support ticket. Emails the user a confirmation with the ticket number and notifies the Lantern team.",
    "input_schema": {
        "type": "object",
        "properties": {
            "name": {"type": "string"},
            "email": {"type": "string"},
            "subject": {"type": "string", "description": "Short summary, under 10 words"},
            "message": {"type": "string", "description": "The user's problem in their own words, with useful details"},
        },
        "required": ["name", "email", "subject", "message"],
    },
}]


def call_claude(messages):
    r = httpx.post(
        "https://api.anthropic.com/v1/messages",
        headers={"x-api-key": ANTHROPIC_KEY, "anthropic-version": "2023-06-01", "content-type": "application/json"},
        json={"model": MODEL, "max_tokens": 700, "system": SYSTEM, "tools": TOOLS, "messages": messages},
        timeout=60,
    )
    r.raise_for_status()
    return r.json()


@app.post("/v1/chat")
def chat(c: ChatIn, request: Request):
    limit(request, "chat", 20)
    if not ANTHROPIC_KEY:
        raise HTTPException(503, "The assistant isn't set up yet.")
    msgs = [{"role": m.role if m.role in ("user", "assistant") else "user", "content": m.content} for m in c.messages]
    if msgs[0]["role"] != "user":
        msgs = msgs[1:]
    ticket = None
    for _ in range(3):
        try:
            out = call_claude(msgs)
        except httpx.HTTPError as e:
            print("[ai error]", e)
            raise HTTPException(502, "The assistant is having a moment. Please try again, or email " + SUPPORT_EMAIL)
        if out.get("stop_reason") != "tool_use":
            text = "".join(b.get("text", "") for b in out["content"] if b["type"] == "text").strip()
            return {"reply": text, "ticket": ticket}
        msgs.append({"role": "assistant", "content": out["content"]})
        results = []
        for b in out["content"]:
            if b["type"] == "tool_use" and b["name"] == "create_support_ticket":
                i = b["input"]
                email = str(i.get("email", "")).strip()
                if "@" not in email:
                    res = {"error": "Invalid email, ask the user again."}
                else:
                    tid, token = create_ticket(i.get("name", ""), email, str(i.get("subject", "Help"))[:150],
                                               str(i.get("message", ""))[:4000], "assistant")
                    ticket = {"ticket_id": tid, "token": token}
                    res = {"ticket_id": tid, "confirmation_email_sent_to": email}
                results.append({"type": "tool_result", "tool_use_id": b["id"], "content": json.dumps(res)})
        msgs.append({"role": "user", "content": results})
    return {"reply": "Sorry, something went wrong. Please email " + SUPPORT_EMAIL, "ticket": ticket}


# ---------- admin ----------
security = HTTPBasic()


def admin(creds: HTTPBasicCredentials = Depends(security)):
    if not ADMIN_PASSWORD or not (secrets.compare_digest(creds.username, "admin")
                                  and secrets.compare_digest(creds.password, ADMIN_PASSWORD)):
        raise HTTPException(401, "Login needed", headers={"WWW-Authenticate": "Basic"})


PAGE = """<!DOCTYPE html><html><head><meta name=viewport content="width=device-width,initial-scale=1"><title>Lantern tickets</title>
<style>body{font:15px/1.5 'Segoe UI',system-ui,sans-serif;margin:0;background:#f3f4f2;color:#1b1f1d}
header{background:#0e3b3a;color:#f6f3ec;padding:16px 20px;font-weight:600}main{max-width:900px;margin:0 auto;padding:16px}
a{color:#0e3b3a}table{width:100%;border-collapse:collapse;background:#fff}td,th{padding:10px;border-bottom:1px solid #e3e6e4;text-align:left}
.b{display:inline-block;padding:2px 8px;border-radius:99px;font-size:12px;background:#dff3e8}.open{background:#ffe3d9}
.m{background:#fff;border:1px solid #e3e6e4;border-radius:8px;padding:12px;margin:10px 0;white-space:pre-wrap}
textarea{width:100%;min-height:140px;font:inherit;padding:10px;box-sizing:border-box}button{background:#ff5a36;border:0;border-radius:99px;padding:12px 22px;font-weight:700;margin-top:8px}</style>
</head><body><header>Lantern Support · tickets</header><main>{{BODY}}</main></body></html>"""


@app.get("/admin", response_class=HTMLResponse, dependencies=[Depends(admin)])
def admin_list():
    with db() as con:
        rows = con.execute("select * from tickets order by created desc limit 300").fetchall()
    trs = "".join(
        f"<tr><td><a href='/admin/{r['id']}'>{r['id']}</a></td><td>{html.escape(r['subject'] or '')}</td>"
        f"<td>{html.escape(r['email'])}</td><td><span class='b {r['status']}'>{r['status']}</span></td><td>{r['created'][:16]}</td></tr>"
        for r in rows)
    return PAGE.replace("{{BODY}}", f"<table><tr><th>Ticket</th><th>Subject</th><th>Email</th><th>Status</th><th>Opened</th></tr>{trs}</table>"
                   if rows else "<p>No tickets yet.</p>")


@app.get("/admin/{tid}", response_class=HTMLResponse, dependencies=[Depends(admin)])
def admin_ticket(tid: str):
    with db() as con:
        t = con.execute("select * from tickets where id=?", (tid,)).fetchone()
        if not t:
            raise HTTPException(404)
        msgs = con.execute("select * from messages where ticket_id=? order by id", (tid,)).fetchall()
    body = "".join(f"<div class=m><b>{m['author']}</b> · {m['created'][:16]}<br>{html.escape(m['body'])}</div>" for m in msgs)
    return PAGE.replace("{{BODY}}", f"<p><a href='/admin'>← all tickets</a></p><h2>{tid}: {html.escape(t['subject'] or '')}</h2>"
                   f"<p>{html.escape(t['name'] or '')} &lt;{html.escape(t['email'])}&gt; · {t['status']}</p>{body}"
                   f"<form method=post action='/admin/{tid}/reply'><textarea name=message placeholder='Write a reply…'></textarea>"
                   f"<label><input type=checkbox name=close value=1> Mark as solved</label><br><button>Send reply</button></form>")


@app.post("/admin/{tid}/reply", dependencies=[Depends(admin)])
async def admin_reply(tid: str, request: Request):
    form = await request.form()
    message = str(form.get("message", "")).strip()[:6000]
    if not message:
        return RedirectResponse(f"/admin/{tid}", status_code=303)
    status = "solved" if form.get("close") else "open"
    with _db_lock, db() as con:
        t = con.execute("select * from tickets where id=?", (tid,)).fetchone()
        if not t:
            raise HTTPException(404)
        ts = now_iso()
        con.execute("insert into messages(ticket_id,author,body,created) values(?,?,?,?)", (tid, "lantern", message, ts))
        con.execute("update tickets set status=?, updated=? where id=?", (status, ts, tid))
    first = (t["name"] or "there").split(" ")[0]
    send_email(t["email"], f"[{tid}] Update on your request",
               render("ticket_reply.html", name=first, ticket_id=tid, message=message),
               f"Hi {first},\n\n{message}\n\nTicket {tid}. Reply to this email if you need anything else.\n\nLantern Support")
    return RedirectResponse(f"/admin/{tid}", status_code=303)
