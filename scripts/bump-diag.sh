#!/bin/bash
for f in ~/bump-aruaru-db.log.before.. ~/bump-aruaru-db.log.after..; do echo "== $f"; grep -E "^error|could not|Blocking|^warning: .*failed" $f | head -4; tail -3 $f; done
