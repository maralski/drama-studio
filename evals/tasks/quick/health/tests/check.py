# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import grade, reply

def check(g):
    health = reply("health.json")
    g("health needs no token", health.status == 200, health.status)
    g("health says what is running", {"status": "ok", "engine": "mock", "busy": False}.items() <= health.json.items(), health.text)
    for name in ("no-token.txt", "wrong-token.txt"):
        refused = reply(name)
        g(f"{name}: refused with 401 and how to sign in", refused.status == 401 and refused.headers.get("www-authenticate") == "Bearer", refused.status)
        g(f"{name}: the answer names the token file of this server", "/home/api-token" in refused.text, refused.text)
    voices = reply("voices.json")
    g("the token opens the library, which is empty", voices.status == 200 and voices.json["voices"] == [], voices.text[:80])

grade(check)
