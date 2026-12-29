import logging
import os
import time

import httpx
import pytest
from fastapi.testclient import TestClient

SECRET = "0123456789abcdef0123456789abcdef01234567"
os.environ.update(STRAVA_CLIENT_ID="4242", STRAVA_CLIENT_SECRET=SECRET)
import app as service


@pytest.fixture
def web(tmp_path, monkeypatch):
    monkeypatch.setattr(service, "INVITES", tmp_path / "invites.txt")
    service.requests_by_ip.clear()
    with TestClient(service.app) as client:
        client.sent = []
        client.answer = httpx.Response(200, json={
            "access_token": "acc", "refresh_token": "ref", "expires_at": 5, "token_type": "Bearer",
            "athlete": {"id": 9, "firstname": "Test", "lastname": "Renner", "city": "Gent"}})

        def strava(request):
            client.sent.append(dict(httpx.QueryParams(request.content.decode())))
            if isinstance(client.answer, Exception):
                raise client.answer
            return client.answer
        service.app.state.http = httpx.AsyncClient(transport=httpx.MockTransport(strava))
        yield client


def ticket(web):
    return web.post("/start", json={"invite": service.new_invite("Emile")}).json()["ticket"]


def test_invite(web):
    code = service.new_invite("Emile # test")
    assert web.post("/start", json={"invite": "AAAA-BBBB-CCCC"}).status_code == 403
    for text in ("", "#", "Emile", "    "):
        assert web.post("/start", json={"invite": text}).status_code == 403
    answer = web.post("/start", json={"invite": " " + code.lower().replace("-", " ")})
    assert answer.status_code == 200 and answer.json()["client_id"] == "4242"
    assert SECRET not in answer.text
    service.INVITES.write_text("", encoding="utf-8")
    assert web.post("/start", json={"invite": code}).status_code == 403


def test_exchange(web):
    answer = web.post("/token", json={"ticket": ticket(web), "code": "c0de"})
    assert web.sent == [{"client_id": "4242", "client_secret": SECRET, "grant_type": "authorization_code", "code": "c0de"}]
    assert answer.json() == {"access_token": "acc", "refresh_token": "ref", "expires_at": 5,
                             "athlete": {"id": 9, "firstname": "Test", "lastname": "Renner"}}
    assert answer.headers["cache-control"] == "no-store"


def test_ticket_is_required(web, monkeypatch):
    good = ticket(web)
    expiry, nonce, signature = good.split(".")
    for bad in ("", "x", "..", f"{int(expiry) + 999}.{nonce}.{signature}", good + "0", "é.é.é"):
        assert web.post("/token", json={"ticket": bad, "code": "c"}).status_code == 403
    now = time.time()
    monkeypatch.setattr(service.time, "time", lambda: now + service.TICKET_SECONDS + 5)
    assert web.post("/token", json={"ticket": good, "code": "c"}).status_code == 403
    assert web.sent == []


def test_refresh_and_errors(web, caplog):
    assert web.post("/refresh", json={"refresh_token": "old"}).json()["refresh_token"] == "ref"
    assert web.sent[-1]["grant_type"] == "refresh_token"
    revoked = {"message": "Bad Request", "errors": [{"resource": "RefreshToken", "field": "refresh_token", "code": "invalid"}]}
    web.answer = httpx.Response(400, json=revoked)
    answer = web.post("/refresh", json={"refresh_token": "old"})
    assert answer.status_code == 400 and answer.json() == revoked
    web.answer = httpx.Response(401, json={"message": "x", "errors": [{"resource": "Application", "field": "", "code": "invalid"}]})
    assert web.post("/refresh", json={"refresh_token": "old"}).status_code == 502
    web.answer = httpx.Response(200, text="<html>")
    assert web.post("/refresh", json={"refresh_token": "old"}).status_code == 502
    web.answer = httpx.ConnectError("no")
    assert web.post("/refresh", json={"refresh_token": "old"}).json() == {"error": "strava_unreachable"}
    web.answer = httpx.Response(429, json={})
    assert web.post("/refresh", json={"refresh_token": "old"}).status_code == 503


def test_nothing_private_in_logs_or_errors(web, caplog):
    caplog.set_level(logging.DEBUG)
    web.answer = httpx.Response(400, json={"message": "privatecode", "errors": [{"resource": "AuthorizationCode", "field": "code", "code": "invalid"}]})
    web.post("/token", json={"ticket": ticket(web), "code": "privatecode"})
    web.post("/refresh", json={"refresh_token": "privatetoken"})
    for private in ("privatecode", "privatetoken", SECRET):
        assert private not in caplog.text
    invalid = web.post("/refresh", json={"refresh_token": "p" * 500})
    assert invalid.status_code == 422 and "ppp" not in invalid.text


def test_rate_limit(web):
    codes = [web.post("/start", json={"invite": "x"}, headers={"x-real-ip": "1.1.1.1"}).status_code for _ in range(61)]
    assert codes[-1] == 429 and codes[-2] == 403
    assert web.post("/start", json={"invite": "x"}, headers={"x-real-ip": "2.2.2.2"}).status_code == 403
