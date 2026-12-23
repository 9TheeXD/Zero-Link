#!/usr/bin/env bash
# `apt-get update` at times hangs for 20 minutes on GitHub's machines, while a new try takes seconds.
for _ in 1 2 3; do
  sudo timeout -k 10 120 apt-get update && exit 0
done
exit 1
