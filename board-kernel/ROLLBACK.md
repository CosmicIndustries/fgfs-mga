# board-kernel rollback

- Survey and build steps change nothing outside `~/cosmic-kernel-docs`, `~/linux-7.4` and `~/builds/ffb-7.4.0-cosmic`. Undo: `rm -rf ~/linux-7.4 ~/builds/ffb-7.4.0-cosmic`.
- After `--install`: `bash ~/cosmic-kernel-docs/rollback-7.4.0-cosmic.sh` removes the menu entry, kernel, initramfs, modules and device trees for `7.4.0-cosmic` only. The default entry is never changed.
- If the test kernel does not boot: power-cycle and let the menu time out; it boots the default (stock 6.1.84). The last-resort copy of the boot folder is `~/cosmic-kernel-docs/backup-*/boot-in-use.tar.gz`.
- Repo: `git revert` the board-kernel commit.
- The Dec 16 7.2 test entry, if you removed it: it isn't needed (its kernel change is 0003), and there's no script to put it back. The copy of the boot folder from that day is `~/cosmic-kernel-docs/backup-20261216-190240/`.
- The boot menu is on the SD card. If the board won't come up at all, put the card in another computer and delete the `# BEGIN cosmic-...` to `# END cosmic-...` block in `boot/extlinux/extlinux.conf` on its rootfs partition.
