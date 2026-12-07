# TINA GUI test checklist

Run this once per version, in FIJI, after the automated tests pass. It covers what the automated tests cannot: dialogs, windows and how things look. Allow about 10–15 minutes.

**You need:** 3 single-plane TIFFs (one can be 16-bit), 1 light-background TIFF if available, 1 multichannel or z-stack TIFF, and two empty folders.

Tick each box, and note anything odd next to it.

## Before you start

- [ ] Process › Binary › Options: note whether **Black background** is on or off: ______

## Workflow 1: Signal Refinement

1. [ ] Launch TINA and choose Signal Refinement. The first dialog shows the polarity guide, the **Bit depth** choice and the LUT choice, and has no "Light background" checkbox anywhere.
2. [ ] Enter 0 or 9 as the number of test images: TINA uses 1 or 7.
3. [ ] Select the multichannel/z-stack TIFF as a test image: TINA stops before processing and explains that only single-plane images are supported.
4. Start again with 2 normal test images (pick the same filename from two folders if you can).
5. [ ] Choose an output folder that already contains a `Signal refinement` folder with TIFFs: TINA asks whether to use it or choose another.
6. [ ] Settings dialog: enter RBR 0. TINA says it must be greater than 0 and asks again.
7. [ ] Enter RBR 50. Processed and binary previews open and tile. Binaries show **black signal on a white background**.
8. [ ] Synchronize Windows opens at the bottom left. The inspection dialog stays on screen at the bottom right while you can still pan and zoom the previews.
9. [ ] Sync Cursor / Image Coordinates / Image Scaling + Synchronize All link the previews.
10. [ ] Click **OK - Continue**. The assessment dialog appears. Rate each image.
11. [ ] Round 2 with a different RBR: the previous round's previews open next to the current ones.
12. [ ] Choose **No - I have chosen…**. The final dialog is prefilled with round 2's settings.
13. [ ] Output folder: the processed and binary TIFFs, plus `<group>_signal_refinement_log_<date-time>.txt`. If two test images had the same name, the second one's files end in `_2`.
14. [ ] Log: ImageJ/Java/OS versions, test image paths, every round and assessment, the final settings and "Completed".
15. [ ] Process › Binary › Options: **Black background** is the same as before you started.
16. [ ] Run Signal Refinement again, then **Cancel** in round 2. The log still records round 1.

## Workflow 2: Signal Standardisation

17. [ ] Choose the same folder for input and output. TINA refuses and asks for a different output folder.
18. [ ] Dialog shows the polarity guide, output polarity guide and **Bit depth** choice, and has no "Light background" checkbox.
19. [ ] Run on a folder containing your test TIFFs, the multichannel file and (on a Mac) any `._` files. The status bar shows progress. The summary counts processed and failed or not supported images, and the run completes.
20. [ ] Log: one line per image (OK / FAILED / NOT SUPPORTED), the software versions, and the bit depth choice.
21. [ ] Run again into the same output folder. TINA offers skip / overwrite / cancel. **Skip** logs the images as SKIPPED, and the first log is still there.
22. [ ] Run a light-background image with the polarity set to dark. The summary mentions a polarity warning and the log line shows it.
23. [ ] With **Keep original bit depth**, a 16-bit input gives a 16-bit output.
24. [ ] Open one output next to its matching refinement preview (same settings). After Image › Adjust › Brightness/Contrast › Reset, they look the same.

## Result

- FIJI version (Help › About ImageJ): ______
- Operating system: ______
- All boxes ticked? ______  Notes:
