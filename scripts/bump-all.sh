#!/bin/bash
for r in ${@:-RS-Sync webeditor-sftp open-cg-cad open-web-server RPoem aruaru-db open-cosmo open-easy-web open-raid-z}; do
  timeout 3000 bash /mnt/f/rsa-rs/scripts/bump.sh $r 2>&1 | tail -6
done
echo ALL-DONE
