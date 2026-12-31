# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import api

api("GET", "/v1/health", bearer="").saved("health.json")
api("GET", "/v1/voices", bearer="").saved("no-token.txt")
api("GET", "/v1/voices", bearer="wrong").saved("wrong-token.txt")
api("GET", "/v1/voices").saved("voices.json")
