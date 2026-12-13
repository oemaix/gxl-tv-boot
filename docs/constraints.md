# Constraints

A constraint is a measured failure that the next change can undo. The
source comments name the same `T-nnnn` numbers. The number is kept so a
comment still resolves. `kept` means this tree follows the row. `open`
means the fault is still present.

Janus OS may later take the packed image from this repository. The
rules below are the boot-loader rules. They do not depend on a Janus
document.

| # | State | Rule |
|---|-------|------|
| T-0132 | kept | `dram_init` reads the trained size through `get_effective_memsize`. The p212 `/memory` node is 2 GiB. Do not read that node. Do not set `mem=`, a CMA size, or SPL `DRAM_SIZE`. BL30, BL301, and BL31 come from the `p212` directory of `amlogic-boot-fip`. Do not copy BL30, BL31, BL33, or a user image out of an eMMC dump. Those stages are AES-CBC and differ by unit. U-Boot scans `mmc2` then `mmc1`. The eMMC is mmc 2 only while SDIO stays enabled. |
| T-0134 | kept | The p212 tree advertises eMMC HS200 at 200 MHz and a 256 MiB `linux,cma` node. The measured card runs DDR at 50 MHz. Delete `mmc-hs200-1_8v` and cap `max-frequency` at 50000000. Leave `mmc-ddr-1_8v` and leave `VDDIO_BOOT` at 1.8 V. Delete `linux,cma`. The mainline `mmc@74000` window is size `0x800`. |
| T-0135 | kept | These boxes boot from soldered eMMC. Pin `CONFIG_BOOTDELAY=2`, leave `AUTOBOOT_KEYED` unset, and set `CONFIG_BOOTCOMMAND` to `run distro_bootcmd`. A delay of 0 or -2, or a keyed autoboot, drops the any-key line. |
| T-0137 | kept | The published p212 BL2 is `gxl gc3c9a84`. Unmodified ACS clock is 912 MHz, with a 1 µs count of 456 and a 100 ns count of 45. On the Bestv unit that fails AddrBus, and the ROM loops. Write 792, 396, and 39, then run `acs_tool.py`, `blx_fix`, and `--bl2sig`. Do not pass the stock Bestv BL2 `gxl g64082aa` to `--bootmk`. This ROM returns `CHK:AA` for that blob on SD. Leave the `pll_set` voltage words. |
| T-0138 | kept | p212 BL30 rejects chip id `0xc0` and resets. Change `bl30.bin` at `0x49d6` from `30 2a 14 d1` to `c0 2a 02 d0` before `blx_fix`. Do not copy the stock BL30 from a dump. |
| T-0139 | kept | `meson_serial_probe` must not call `meson_serial_set_baud` or `meson_serial_init`. `meson_serial_setbrg` must not write REG5. The BL2 UART programming stays. Otherwise the banner does not follow `<debug_uart>`. |
| T-0152 | kept | Do not unmask SError in `start.S`. `msr daifset, #0xf` stays. The handler runs before the console exists. |
| T-0153 | kept | The p212 early stack `0x20000000` is the middle of a 1 GiB board. Keep `CONFIG_CUSTOM_SYS_INIT_SP_ADDR=0x04000000`. |
| T-0165 | kept | Write 0 to the GX watchdog at `0xc11098d0`. Keep the UART skip, masked SError, the early stack, and `get_effective_memsize`. Do not put the earlier scan marks back. |
| T-0166 | kept | Keep the `R` line and the two-digit initcall marks. A stop then names the last call that returned. Do not remove the marks while some boots still stop before the banner. |
| T-0167 | kept | Write the eMMC in blocks of at most `0x10`, and read the same blocks back. A larger write has hung. Do not write eMMC sector 0 past byte `0x1BB`. The DOS table stays. |
| T-0169 | kept | The printed rails are four `mov` immediates in `bl21.bin`. Set those four to 1070 mV. Leave `pll_set`, `bl2.bin` `0x3948`, and `bl31.img`. |
| T-0170 | kept | Keep the p212 `ddr_set` body. The stock body resets this BL2 after `DataBus test pass!`. Change only the clock words in T-0137 and the four rail moves in T-0169. |
| T-0172 | open | A finished load is not a boot candidate until `crc32` of the buffer equals the file CRC. Do not `booti` or `sysboot` a buffer with a different CRC. |
| T-0173 | open | Do not type into a hung `load` line. Power-cycle with the eMMC mask pad held. Do not repeat the full eMMC load at `0x08200000` until the short read in `docs/ram-check.md` has returned. |
| T-0174 | open | `sha fail.` on one SD boot is not proof that the stored card is wrong. The next boot of the same card reached `=>`. Do not copy the stock BL2 because of that line. An eMMC boot of the later FIP write has not been logged in this repository. |
