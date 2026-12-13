# Issues

Each row is a fault seen on the Bestv R3300-L unless the row names
another unit. "Open" means the fault is still present or still
unseparated. "Handled" means this tree already takes the measured
action.

## Handled

| Symptom | Suspect | Check | Action in this tree |
|---------|---------|-------|---------------------|
| 912 MHz, timing 13, `AddrBus test failed!!!`, ROM loops | Published p212 ACS clock | BL2 prints `gxl gc3c9a84` and 912 MHz | Pack writes 792, 396, and 39 |
| `Wrong chip c0`, reset | p212 BL30 chip mask | BL30 prints `OPS=0xc2` | Pack changes `bl30.bin` `0x49d6` to `c0 2a 02 d0` |
| `<debug_uart>`, no banner | U-Boot UART probe rewrites the BL2 baud setup | Banner never follows the debug announce | Serial probe leaves the BL2 UART programming |
| Abort on the early stack, `sp` near `0x1fff7c40` | p212 stack at `0x20000000`, the middle of 1 GiB | Abort frame sits on that stack | Early stack is `0x04000000` |
| Abort before the console exists | SError unmasked in `start.S` | Handler runs with no console | SError, IRQ, and FIQ stay masked |
| Every unit reported as 2 GiB | `dram_init` reads the p212 `/memory` node | That node is 2 GiB | `dram_init` reads the trained size |
| eMMC stops at HS200 | p212 tree advertises 200 MHz HS200 | Lab card runs DDR at 50 MHz | Delete HS200, cap 50 MHz, keep 1.8 V DDR |
| Stock body copied into this BL2 resets after `DataBus test pass!` | Stock `ddr_set` body, including the 28-byte tail | Reset after DataBus, with or without 1070 mV | Keep the p212 `ddr_set`. Change only the four rail moves to 1070 mV |
| Large eMMC write prints no result | MMC write path on this unit | One-block and 16-block writes later returned | Write at most 16 blocks and read back |
| SD boot refused with `CHK:AA` | Stock Bestv BL2 on this ROM's SD check | Same blob passes `CHK:0` from eMMC | Use the signed p212 BL2 |

## Open

| Symptom | What is known | What to suspect | What not to do |
|---------|---------------|-----------------|----------------|
| `load mmc 2:1 08200000 /vmlinuz` prints no byte count | The same hang happened on earlier eMMC loads. The operator power-cycled it | MMC path, DMA wait, or a DRAM access that does not return. The hang alone does not show bad RAM | Do not type into the hung line. Do not repeat the full load at `0x08200000` until the short read in the RAM check has returned |
| USB load prints the file size and CRC `e69e10b9` | File CRC is `29802e81`. The CRC stayed `e69e10b9` on a second read. Five addresses `0x1e0000` apart read the same 32-byte window. CPU writes at `0x0c000000` and `0x0c1e0000` stayed distinct | USB DMA, a later read of that range, stale cache lines, a partial alias, buffer reuse, or DRAM under a long transfer | Do not boot that buffer. Do not copy the stock `ddr_set` body because of this CRC |
| `sha fail.` twice after `[BL31]: GXL CPU setup!` | Happened on an SD boot of this FIP. The next SD boot of the same card reached `=>` | RAM, DMA, or the SHA path during that boot. The stored SD image is not permanently wrong | Do not treat that line as an eMMC content error. Do not copy the stock BL2 because of it |
| `Starting kernel ...` then a synchronous abort | One USB `sysboot` reached the Image entry and aborted. Raw `elr` was `0x0a5630f0` | The bytes at the entry address were not the file's `primary_entry` bytes on a later read of the same buffer | Do not jump to a buffer whose CRC is not the file CRC |
| Board id prints 6, 7, or 8 | The same unit has printed more than one id | ADC or board-id sampling | Do not freeze one id into the loader |
| `ddrt` differs from the stock dump in 39 bytes | The card still passed DataBus and AddrBus | A later long transfer may still see that table | Do not copy the stock `ddrt` as the fix for the CRC or the hang |
| `rd_adj_per` is `100 100 88 95 95 100` on the card and `100 100 95 95 95 95` in the dump | This BL2 applies those scales when the first bytes are non-zero | DX0 and DX3 read scale differ from the dump | Do not copy the dump values alone. The stock body already reset this BL2 |

## How to read a stop

Record the last line that printed. A new ROM banner with no
`Resetting CPU` is a power cycle or a reset the log did not name. A
banner after `Resetting CPU` is the board. An idle `=>` prompt is
alive. A hang is a command or a boot step that prints no result and no
new prompt.

`Unknown command` is a result. `mw` returns to `=>` with no other line.
