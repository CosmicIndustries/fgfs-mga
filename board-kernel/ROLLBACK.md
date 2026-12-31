# board-kernel rollback

- Survey and build steps change nothing outside `~/cosmic-kernel-docs`, `~/linux-7.4` and `~/builds/ffb-7.4.0-cosmic`. Undo: `rm -rf ~/linux-7.4 ~/builds/ffb-7.4.0-cosmic`.
- After `--install`: `bash ~/cosmic-kernel-docs/rollback-7.4.0-cosmic.sh` removes the menu entry, kernel, initramfs, modules and device trees for `7.4.0-cosmic` only. The default entry is never changed.
- If the test kernel does not boot: power-cycle and let the menu time out; it boots the default (stock 6.1.84). The last-resort copy of the boot folder is `~/cosmic-kernel-docs/backup-*/boot-in-use.tar.gz`.
- Repo: `git revert` the board-kernel commit.
