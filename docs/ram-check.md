# RAM and load check

This check separates a hung eMMC load from a finished load that left
the wrong bytes in RAM. It does not write the eMMC. It does not boot
the kernel.

Stop if a command prints no result line and no `=>`. Power-cycle with
the eMMC mask pad held, wait for `=>`, and start again at step 1.

`mw` returns to `=>` with no other line. `Unknown command` is a result.

The measured Image is 49441280 bytes, `0x2f26a00`, CRC `29802e81`.
Another payload uses its own size and CRC. The addresses below are the
ones this check has used.

## Already separated

| Claim | Why |
|-------|-----|
| The USB file is the wrong file | A copy of the stick matched the host file, CRC `29802e81` |
| The USB load read a short file | The printed count was 49441280 |
| The wrong CRC was a one-time read glitch | The same buffer printed `e69e10b9` twice |
| Every window in that buffer was wrong | The head and several later windows matched the file |
| A global CPU alias of `0x1e0000` | Writes at `0x0c000000` and `0x0c1e0000` kept two different words |

## Factors still open

1. The USB DMA wrote the wrong bytes.
2. The DMA wrote the file, and a later CPU read of that range returns another window.
3. The data cache kept stale lines after the DMA.
4. A remaining DDR difference, including `ddrt` and `rd_adj_per`, changes RAM under a long transfer.
5. An address alias exists only in part of the range.
6. The load path reused one buffer and wrote that buffer to several destinations.
7. DRAM cells in this range are bad.
8. The eMMC hang is the MMC path, and the USB CRC fault is a separate fault.

## Step 1. CPU writes

```text
mw.l 0a3830f0 11111111 1
mw.l 0a5630f0 22222222 1
mw.l 0a7430f0 33333333 1
mw.l 0a9230f0 44444444 1
mw.l 0ab030f0 55555555 1
md.l 0a3830f0 1
md.l 0a5630f0 1
md.l 0a7430f0 1
md.l 0a9230f0 1
md.l 0ab030f0 1
mw.l 08200000 a5a5a5a5 400
crc32 08200000 1000
mw.l 0c000000 a5a5a5a5 400
crc32 0c000000 1000
```

| Result | Meaning |
|--------|---------|
| The five `md` lines print `11111111`, `22222222`, `33333333`, `44444444`, `55555555` | CPU reads of those five addresses are distinct |
| Two or more of those `md` lines print the same word | CPU reads of this chain alias, or the later write did not land |
| Both `crc32` lines print `4a9d36c6` | The CPU can fill and read `0x1000` bytes at `0x08200000` and at `0x0c000000` |
| A `crc32` line differs from `4a9d36c6`, or an `md` word differs from the written word | That address does not hold a CPU write |
| A command prints no `=>` | Stop. This CPU access did not return |

This step overwrites the previous kernel buffer. That buffer is already
not the file.

## Step 2. Data cache

```text
dcache
```

| Result | Meaning |
|--------|---------|
| `Unknown command 'dcache'` | This image has no `dcache` command. Leave the cache factor open. Continue at step 3 |
| `Data (writethrough) Cache is ON` or `OFF` | The command exists. Continue with the next batch |

If `dcache` exists:

```text
dcache off
mw.l 0a3830f0 11111111 1
mw.l 0a5630f0 22222222 1
mw.l 0a7430f0 33333333 1
mw.l 0a9230f0 44444444 1
mw.l 0ab030f0 55555555 1
md.l 0a3830f0 1
md.l 0a5630f0 1
md.l 0a7430f0 1
md.l 0a9230f0 1
md.l 0ab030f0 1
```

Then do step 3 with the cache still off. After that USB CRC, run
`dcache on` before any later boot of the kernel. Do not boot the kernel
in this check.

| Result | Meaning |
|--------|---------|
| With cache off, the USB CRC at `0x0c000000` is `29802e81`, and with cache on it was not | The cache path is the fault for that load |
| With cache off, the USB CRC is still wrong | The cache is not the only fault |
| The five CPU words stay distinct with cache off and aliased with cache on | The alias is in the cache path |

## Step 3. USB load to `0x0c000000`

`0x0c000000` plus `0x2f26a00` ends at `0x0ef26a00`, inside the first
1 GiB.

```text
usb start
usb storage
load usb 0:1 0c000000 /vmlinuz
crc32 0c000000 2f26a00
md.l 0c000000 4
md.l 0e1830f0 4
```

`0x0e1830f0` is `0x0c000000 + 0x21830f0`. The measured file words there
are `00657461 63617274`.

| Result | Meaning |
|--------|---------|
| `49441280 bytes read`, CRC `29802e81`, and both `md` lines match the file | USB DMA can place this file at `0x0c000000`. The earlier fault is tied to destination `0x08200000`, or to that earlier boot |
| The byte count is right and the CRC is not `29802e81` | The USB path can finish and still leave the wrong bytes |
| `load` prints no byte count | Stop. The USB load to this address did not return |
| `usb start` finds no storage device | Stop. Do not load |

## Step 4. eMMC load to `0x0c000000`

This step does not repeat the hung load at `0x08200000`.

```text
mmc dev 2
size mmc 2:1 /vmlinuz
printenv filesize
```

| Result | Meaning |
|--------|---------|
| `filesize=2f26a00` | The eMMC file size matches the measured Image. Continue |
| `mmc dev 2` or `size` prints no result | Stop |
| `filesize` is another value | The eMMC file is not this Image. Stop this step |

```text
load mmc 2:1 0c000000 /vmlinuz
crc32 0c000000 2f26a00
md.l 0c000000 4
md.l 0e1830f0 4
```

| Result | Meaning |
|--------|---------|
| `49441280 bytes read` and CRC `29802e81` | The eMMC path can place this file at `0x0c000000`. The hang at `0x08200000` is tied to that destination or to that earlier command |
| The byte count is right and the CRC is wrong | The eMMC path can finish and still leave the wrong bytes. Compare the CRC with the USB CRC from step 3 |
| `load` prints no byte count | Stop. The eMMC hang also happens at `0x0c000000` |

## Step 5. One short eMMC read at `0x08200000`

Run this only after step 1 has shown that the CPU can fill
`0x08200000`. The length is `0x100000`. The first 1 MiB of the measured
Image has CRC `cd28b66c`.

```text
load mmc 2:1 08200000 /vmlinuz 100000 0
crc32 08200000 100000
md.l 08200000 4
```

| Result | Meaning |
|--------|---------|
| `1048576 bytes read` and CRC `cd28b66c` | A 1 MiB eMMC read can land at `0x08200000`. The hang is in the longer transfer |
| The byte count is right and the CRC is wrong | The short eMMC read finished and the bytes are wrong |
| `load` prints no byte count | Stop. The hang starts inside the first 1 MiB at this destination |

Do not start the full `load mmc 2:1 08200000 /vmlinuz` again in this
check. That command is the hang already recorded.

## Step 6. Buffer reuse

Run this only after one load in step 3 or step 4 has printed the byte
count. Read the loaded window and the window `0x1e0000` later, before
any second load.

For a load at `0x0c000000`:

```text
md.l 0e1830f0 8
md.l 0e3630f0 8
md.l 0e5430f0 8
```

The measured file words at those offsets are the string window, then
`94005d5a 94005d6f`, then zeros.

| Result | Meaning |
|--------|---------|
| The three windows match the file | This load did not repeat the string window at `+0x1e0000` |
| The three windows are the same string | The load path reused one buffer |
| Step 3 and step 4 disagree | The repeat follows one load path |

## Step 7. DDR parameters

Do not change `ddrt`, `rd_adj_per`, or the `ddr_set` body until steps 1
through 6 have a result. A DDR change is a new card. The stock
`ddr_set` body already restarted this BL2 after `DataBus test pass!`.
`AddrBus test pass!` on the current card does not close the remaining
DDR differences. It also does not make those differences the first
test.

## How a factor is closed

| Factor | Closed when |
|--------|-------------|
| 1. USB DMA wrote the wrong bytes | A USB load prints the byte count and the CRC is `29802e81` |
| 2. Later CPU read returns another window | Step 1 keeps the five CPU words distinct, and a load whose CRC matches still reads those file windows |
| 3. Data cache | `dcache off` and `dcache` on give the same CRC, or the command is absent and a later image is needed |
| 4. Remaining DDR differences | Steps 1 through 6 already give a matching CRC and a returning eMMC load. A DDR change is then a separate card |
| 5. Partial address alias | Step 1 keeps the five words distinct, and step 6 reads three different file windows |
| 6. Reused load buffer | Step 6 reads three different file windows after the load |
| 7. Bad DRAM cells | Step 1 holds the CPU writes, and one DMA load into that range keeps CRC `29802e81` |
| 8. eMMC hang is only the MMC path | Step 4 returns at `0x0c000000`, and step 5 shows whether `0x08200000` accepts a 1 MiB eMMC read |

A matching CRC is the condition for any later `booti`.
