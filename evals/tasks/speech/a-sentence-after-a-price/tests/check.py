# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import grade

# One refused script is a bug here: the price was accepted, and saying the next sentence again can't change it.
grade(lambda g: g.everyday(least=1))
