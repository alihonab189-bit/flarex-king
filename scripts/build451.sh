#!/bin/bash
# v4.5.1 resume build — detached, logs to build451e.log
source /home/z/my-project/scripts/env.sh
cd /home/z/my-project/reelzo
exec flutter build apk --release --target-platform android-arm64
