"""Koppelt Vélodrome-spelers aan Strava zonder het Client Secret mee te leveren.

Het spel stuurt de eenmalige code of het refresh token hierheen; deze dienst voegt
het secret toe en geeft Strava's antwoord terug. Er wordt niets bewaard en codes,
tokens en namen komen niet in de logs. Ritten gaan rechtstreeks van het spel naar Strava.
"""
import hashlib
import hmac
import logging
import os
import secrets
import sys
import time
from collections import defaultdict, deque
from contextlib import asynccontextmanager
from pathlib import Path

import httpx
from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

TOKEN_URL = "https://www.strava.com/oauth/token"
INVITES = Path(os.environ.get("STRAVA_INVITES", Path(__file__).with_name("invites.txt")))
TICKET_SECONDS = 15 * 60
REQUESTS_PER_MINUTE = 60
ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # Zonder I, O, 0 en 1.
log = logging.getLogger("uvicorn.error")
requests_by_ip: dict[str, deque] = defaultdict(deque)


class Problem(Exception):
    def __init__(self, status: int, error: str):
        self.status, self.error = status, error


class Start(BaseModel):
    invite: str = Field(max_length=64)


class Exchange(BaseModel):
    ticket: str = Field(max_length=200)
    code: str = Field(min_length=1, max_length=200)


class Refresh(BaseModel):
    refresh_token: str = Field(min_length=1, max_length=200)


def client_id() -> str:
    return os.environ["STRAVA_CLIENT_ID"].strip()


def client_secret() -> str:
    return os.environ["STRAVA_CLIENT_SECRET"].strip()


def normalize(code: str) -> str:
    return "".join(c for c in code.upper() if c.isalnum())


def invited(code: str) -> bool:
    """Leest het bestand telkens opnieuw: een code toevoegen of schrappen werkt meteen."""
    code = normalize(code)
    if len(code) < 8 or not INVITES.is_file():
        return False
    known = [normalize(line.split("#")[0]) for line in INVITES.read_text(encoding="utf-8").splitlines()]
    # Elke code vergelijken, zodat de antwoordtijd niets verraadt.
    return any([hmac.compare_digest(code.encode(), entry.encode()) for entry in known if entry])


def _sign(payload: str) -> str:
    return hmac.new(client_secret().encode(), b"velodrome-ticket|" + payload.encode(), hashlib.sha256).hexdigest()


def make_ticket() -> str:
    payload = f"{int(time.time()) + TICKET_SECONDS}.{secrets.token_hex(8)}"
    return f"{payload}.{_sign(payload)}"


def valid_ticket(ticket: str) -> bool:
    payload, _, signature = ticket.rpartition(".")
    if not hmac.compare_digest(_sign(payload).encode(), signature.encode()):
        return False
    return int(payload.split(".")[0]) >= time.time()


def limit(request: Request) -> None:
    # Alleen nginx bereikt deze dienst (127.0.0.1), dus X-Real-IP is te vertrouwen.
    address = request.headers.get("x-real-ip") or (request.client.host if request.client else "")
    now = time.monotonic()
    if len(requests_by_ip) > 5000:
        requests_by_ip.clear()
    recent = requests_by_ip[address]
    while recent and now - recent[0] > 60:
        recent.popleft()
    if len(recent) >= REQUESTS_PER_MINUTE:
        raise Problem(429, "rate_limited")
    recent.append(now)


@asynccontextmanager
async def lifespan(app: FastAPI):
    if not client_id().isdigit() or not client_secret():
        raise RuntimeError("STRAVA_CLIENT_ID of STRAVA_CLIENT_SECRET ontbreekt of is ongeldig")
    async with httpx.AsyncClient(timeout=15) as client:
        app.state.http = client
        yield


app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)


@app.exception_handler(Problem)
async def on_problem(_request: Request, problem: Problem):
    return JSONResponse({"error": problem.error}, problem.status)


@app.exception_handler(RequestValidationError)
async def on_invalid(_request: Request, _error: RequestValidationError):
    # Het standaardantwoord herhaalt de invoer, dus ook een token.
    return JSONResponse({"error": "bad_request"}, 422)


async def ask_strava(request: Request, fields: dict) -> JSONResponse:
    try:
        response = await request.app.state.http.post(
            TOKEN_URL, data={"client_id": client_id(), "client_secret": client_secret(), **fields})
        data = response.json()
    except (httpx.HTTPError, ValueError) as error:
        log.warning("Strava niet bereikbaar: %s", type(error).__name__)
        raise Problem(502, "strava_unreachable")
    if not isinstance(data, dict):
        raise Problem(502, "strava_unreachable")
    if response.status_code == 200:
        result = {key: data[key] for key in ("access_token", "refresh_token", "expires_at") if key in data}
        athlete = data.get("athlete")
        if isinstance(athlete, dict):
            result["athlete"] = {key: athlete.get(key) for key in ("id", "firstname", "lastname")}
        return JSONResponse(result, headers={"Cache-Control": "no-store"})
    errors = [{key: str(item.get(key, "")) for key in ("resource", "field", "code")}
              for item in data.get("errors") or [] if isinstance(item, dict)]
    log.warning("Strava antwoordt %s: %s", response.status_code, errors)
    if any(item["resource"] == "Application" for item in errors):
        # Fout in onze eigen configuratie; de speler kan daar niets aan doen.
        raise Problem(502, "misconfigured")
    if response.status_code == 429 or response.status_code >= 500:
        raise Problem(503, "strava_unreachable")
    return JSONResponse({"message": str(data.get("message", ""))[:200], "errors": errors}, response.status_code)


@app.get("/health")
async def health():
    return {"ok": True}


@app.post("/start")
async def start(body: Start, request: Request):
    """Controleert de uitnodigingscode voordat er een Strava-plaats gebruikt wordt."""
    limit(request)
    if not invited(body.invite):
        raise Problem(403, "invite_invalid")
    return {"client_id": client_id(), "ticket": make_ticket()}


@app.post("/token")
async def token(body: Exchange, request: Request):
    limit(request)
    if not valid_ticket(body.ticket):
        raise Problem(403, "ticket_invalid")
    return await ask_strava(request, {"grant_type": "authorization_code", "code": body.code})


@app.post("/refresh")
async def refresh(body: Refresh, request: Request):
    # Het refresh token is hier zelf het bewijs; een ingetrokken code verbreekt dus geen koppeling.
    limit(request)
    return await ask_strava(request, {"grant_type": "refresh_token", "refresh_token": body.refresh_token})


def new_invite(name: str) -> str:
    code = "-".join("".join(secrets.choice(ALPHABET) for _ in range(4)) for _ in range(3))
    with INVITES.open("a", encoding="utf-8") as file:
        file.write(f"{code}  # {' '.join(name.split()).replace('#', '')}\n")
    return code


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] != "nieuw":
        sys.exit('Gebruik: python app.py nieuw "Naam van de speler"')
    print(new_invite(sys.argv[2]))
