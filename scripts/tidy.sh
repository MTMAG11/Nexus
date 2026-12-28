#!/bin/bash
# "make tidy": removes what tests left behind and can make again. Nothing else, ever (docs/workspace.md).
exec "$(dirname "$0")/storage.sh" clean
