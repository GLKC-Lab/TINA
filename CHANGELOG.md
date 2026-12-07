# Changelog

All notable changes to TINA will be documented in this file.

## [1.1.0] - Unreleased

### Fixed

- Signal Standardisation no longer reports "Completed successfully" when images fail. Each image's outcome (OK, FAILED, NOT SUPPORTED, SKIPPED) is recorded in the log, and an image that cannot be opened no longer stops the batch.
- Hidden system files (names starting with `.`, such as macOS `._image.tif` files) are ignored instead of causing errors.
- Multi-plane images (stacks, multichannel, time series) are detected and reported instead of being only partly processed.
- Removed the separate **Light background** Subtract Background option. TINA already inverts light-background images through the original polarity setting, so ticking both applied the light-background correction to an image that was already dark-background.
- Output polarity is now applied from the known image state (every image has a dark background after TINA's polarity step) instead of a mean-intensity threshold (mean > 127), so every image in a batch is treated identically.
- TINA no longer leaves ImageJ's global **Black background** binary option switched off. It is changed only for the Make Binary preview step and restored immediately afterwards with `saveSettings()`/`restoreSettings()`.
- Two test images with the same filename no longer overwrite each other's preview files.

### Added

- Bit depth option in both workflows: **Convert to 8-bit** (v1.0.x behaviour, default) or **Keep original bit depth**. Images are never converted to a higher bit depth; RGB images are always converted to 8-bit greyscale.
- Polarity guidance in the workflow dialogs, and a polarity check that warns when an image's background still appears light after the polarity step. The check never changes pixel values.
- Overwrite protection: the output folder must differ from the input folder, and TINA asks before overwriting existing output or refinement files.
- Log filenames include the date and time, so earlier logs are never overwritten.
- Logs record the ImageJ, Java and operating system versions, the 8-bit conversion scaling preference, full test image paths, and per-image type and size.
- Logs are written as the workflow runs, so cancelled or interrupted runs keep a record of completed work.
- Input validation for the rolling ball radius and number of test images.
- Batch progress shown in the FIJI status bar.

### Changed

- Output files keep the original file name plus the TINA suffix (previously spaces, brackets and some other characters were replaced with `_`).
- The final settings dialog in Signal Refinement is prefilled with the last tested round.
- The final settings dialog no longer asks for the group name again.

### Compatibility

- The Subtract Background, median filter, 8-bit conversion and calibration steps are unchanged. The default bit depth choice (Convert to 8-bit) reproduces v1.0.x.
- Results differ from v1.0.1 only where v1.0.1 behaved incorrectly: runs where both light input polarity and the Light background option were selected, and batch images whose output polarity was decided differently by the mean > 127 rule.

## [1.0.1] - 2026-07-17

### Improved

- Refined the interactive Signal Refinement workflow with clearer Signal Optimisation terminology.
- Expanded the preview-inspection guidance for linked cursor, image-coordinate, and image-scaling comparison.
- Replaced the blocking preview prompt with a controlled inspection dialog that remains visible while preview images are interactive.
- Improved positioning of the ImageJ **Synchronize Windows** controller.
- Improved cleanup of the Synchronize Windows controller before preview images are closed.

### Changed

- Replaced the generic **Continue?** choice with **Continue Signal Optimisation?**.
- Updated the continuation options to:
  - **Yes - Trial another combination of signal optimisation settings**
  - **No - I have chosen my signal optimisation settings**
- Updated software version identifiers and processing logs to v1.0.1.

### Compatibility

- No changes were made to the background-subtraction algorithm, processing sequence, output image format, calibration preservation, or quantitative behaviour introduced in v1.0.0.

## [1.0.0] - 2026-05-14

### Initial release

- Signal Refinement Workflow for interactive background correction calibration.
- Signal Standardisation Workflow for batch preprocessing.
- Rolling ball background subtraction with configurable parameters.
- Image polarity standardisation.
- Optional median filter for noise reduction.
- Calibration metadata preservation.
- Automated processing logs for both workflows.
