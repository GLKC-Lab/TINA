// ============================================================================
// TINA
// A workflow for microscopy image optimisation and batch preprocessing
// prior to quantitative analysis.
//
// Description:
// TINA is an open-source ImageJ/FIJI workflow designed to support
// reproducible microscopy image preprocessing through guided signal refinement,
// standardised batch processing, and export consistency prior to downstream
// segmentation and quantitative analysis.
//
// Current functionality includes:
// - Signal refinement workflows for background correction calibration
// - Signal standardisation workflows for batch preprocessing
// - Image polarity standardisation
// - Optional median filtering for noise reduction
// - Reproducibility-focused processing logs
// - Calibration metadata preservation
//
// Designed for broad compatibility across microscopy modalities,
// including immunofluorescence, brightfield, histological,
// and other biological imaging applications.
//
// Developed using FIJI / ImageJ macro language.
//
// Authors:    GL Kennedy-Clark, P. Jobling
//             University of Newcastle, Australia
// Contact:    https://github.com/GLKC-Lab/TINA
// DOI:        https://doi.org/10.5281/zenodo.20541754
// Licence:    MIT
// ============================================================================
// Version: 1.1.0
// ============================================================================

// Single source of truth for the version reported in dialogs and logs.
var TINA_VERSION = "1.1.0";

// Polarity labels used throughout the GUI and logs.
var POLARITY_DARK = "Dark background with bright signal";
var POLARITY_LIGHT = "Light background with dark signal";

// Bit depth options. TINA can keep each image's original bit depth or convert
// down to 8-bit; it never converts up to a higher bit depth.
var BITDEPTH_KEEP = "Keep original bit depth";
var BITDEPTH_8BIT = "Convert to 8-bit";
var bitDepthMode = "Convert to 8-bit";

// True when running without dialogs (see runHeadless). Progress is printed.
var headlessMode = false;

macro "TINA" {
    // With an argument string (e.g. from runMacro or the command line), TINA
    // runs in headless mode without dialogs. See runHeadless() for options.
    headlessArgs = getArgument();
    if (headlessArgs != "") {
        runHeadless(headlessArgs);
    } else {
        runInteractive();
    }
}

function runInteractive() {
    Dialog.create("TINA");
    Dialog.addMessage("A workflow for microscopy image optimisation and batch preprocessing prior to quantitative analysis.");
    Dialog.addMessage("Select the preprocessing workflow to perform:");
    Dialog.addChoice("Workflow type", newArray("Signal Refinement Workflow", "Signal Standardisation Workflow"), "Signal Refinement Workflow");
    Dialog.show();

    workflow = Dialog.getChoice();

    if (workflow == "Signal Refinement Workflow") {
        runSignalRefinementWorkflow();
    } else {
        runSignalStandardisationWorkflow();
    }
}

// ============================================================================
// WORKFLOW 1: SIGNAL REFINEMENT
// ============================================================================

function runSignalRefinementWorkflow() {
    requires("1.53");

    Dialog.create("Signal Refinement Workflow");
    Dialog.addMessage("Evaluate background correction settings using representative test images before applying them across the full image set.");
    Dialog.addNumber("Number of test images (1-7)", 3);
    Dialog.addString("Experimental group or image set name", "Group_A");
    Dialog.addChoice("Original image polarity", newArray(POLARITY_DARK, POLARITY_LIGHT), POLARITY_DARK);
    Dialog.addMessage(getPolarityGuidanceText());
    Dialog.addChoice("Bit depth for processing", newArray(BITDEPTH_8BIT, BITDEPTH_KEEP), BITDEPTH_8BIT);
    Dialog.addMessage(getBitDepthGuidanceText());
    Dialog.addChoice("Viewing LUT for processed preview", newArray("Fire", "Grays", "Green", "Cyan", "Magenta", "Red", "Blue"), "Fire");
    Dialog.addCheckbox("Open Synchronize Windows during comparison", true);
    Dialog.show();

    numTestImages = Dialog.getNumber();
    groupName = Dialog.getString();
    inputPolarity = Dialog.getChoice();
    bitDepthMode = Dialog.getChoice();
    previewLUT = Dialog.getChoice();
    syncComparisonWindows = Dialog.getCheckbox();

    if (isNaN(numTestImages)) {
        exit("The number of test images must be a whole number from 1 to 7.");
    }
    numTestImages = round(numTestImages);
    if (numTestImages < 1) {
        numTestImages = 1;
    }
    if (numTestImages > 7) {
        numTestImages = 7;
    }

    imagePaths = newArray(numTestImages);

    for (i = 0; i < numTestImages; i++) {
        imagePaths[i] = File.openDialog("Select TIFF test image " + (i + 1) + " of " + numTestImages);
        if (imagePaths[i] == "") {
            exit("Image selection cancelled.");
        }
    }

    // Unique, filename-safe labels for each test image. Two test images with
    // the same filename (from different folders) would otherwise overwrite
    // each other's preview files.
    imageLabels = makeUniqueImageLabels(imagePaths);

    // Check that every test image can be opened, is a single plane, and
    // appears to match the selected polarity, before any processing starts.
    imageInfo = checkTestImages(imagePaths, imageLabels, inputPolarity);

    optDir = chooseSignalRefinementFolder();
    outputBase = File.getParent(optDir) + File.separator;

    runTimestamp = getTimestampString();
    logPath = optDir + safeFilename(groupName) + "_signal_refinement_log_" + getFilenameTimestamp() + ".txt";

    // The log is written at the start and extended after every round, so the
    // record of completed rounds survives if the workflow is cancelled.
    writeSignalRefinementLogHeader(logPath, groupName, runTimestamp, inputPolarity, previewLUT, numTestImages, outputBase, optDir, imagePaths, imageLabels, imageInfo);

    roundCount = 0;
    keepTesting = 1;
    previousSettingsLabel = "";

    // Settings dialog defaults; updated to the last tested round.
    rbr = 50;
    slidingParaboloid = 1;
    disableSmoothing = 0;
    applyMedianRefinement = 1;

    while (keepTesting == 1) {
        Dialog.create("Background Correction Settings");
        Dialog.addMessage("Select the rolling ball radius and background correction options to evaluate.");
        Dialog.addMessage("RBR guide: lower RBR values produce stronger background correction, while higher RBR values produce weaker background correction.");
        Dialog.addNumber("Rolling ball radius (pixels)", rbr);
        Dialog.addCheckbox("Sliding paraboloid", slidingParaboloid);
        Dialog.addCheckbox("Disable smoothing", disableSmoothing);
        Dialog.addChoice("Apply median filter to reduce noise after background correction?", newArray("Yes", "No"), yesNo(applyMedianRefinement));
        Dialog.addMessage(getLightBackgroundNoteText());
        Dialog.show();

        rbr = Dialog.getNumber();
        slidingParaboloid = Dialog.getCheckbox();
        disableSmoothing = Dialog.getCheckbox();
        noiseReductionChoice = Dialog.getChoice();

        if (!isValidRBR(rbr)) {
            showMessage("Invalid rolling ball radius", "The rolling ball radius must be a number greater than 0.\n\nPlease enter the settings again.");
            rbr = 50;
            continue;
        }

        applyMedianRefinement = 0;
        if (noiseReductionChoice == "Yes") {
            applyMedianRefinement = 1;
        }

        roundCount = roundCount + 1;

        settingsLabel = buildSettingsLabel(rbr, slidingParaboloid, disableSmoothing, applyMedianRefinement);

        roundLog = "Round " + roundCount + ": RBR=" + rbr;
        roundLog = roundLog + ", Sliding paraboloid=" + yesNo(slidingParaboloid);
        roundLog = roundLog + ", Disable smoothing=" + yesNo(disableSmoothing);
        roundLog = roundLog + ", Median filter for noise reduction after background correction=" + yesNo(applyMedianRefinement) + "\n";

        roundSummary = "Signal refinement assessment results for this round:\n\n";
        countOverCorrected = 0;
        countSuitable = 0;
        countUnderCorrected = 0;

        for (i = 0; i < numTestImages; i++) {
            currentAssessment = processOneSignalRefinementImage(
                imagePaths[i],
                imageLabels[i],
                optDir,
                settingsLabel,
                previousSettingsLabel,
                rbr,
                slidingParaboloid,
                disableSmoothing,
                inputPolarity,
                previewLUT,
                applyMedianRefinement,
                syncComparisonWindows
            );

            roundSummary = roundSummary + imageLabels[i] + ": " + currentAssessment + "\n";
            roundLog = roundLog + "    " + imageLabels[i] + ": " + currentAssessment + "\n";

            if (currentAssessment == "RBR too low: over-corrected background") {
                countOverCorrected = countOverCorrected + 1;
            }
            if (currentAssessment == "Suitable background correction") {
                countSuitable = countSuitable + 1;
            }
            if (currentAssessment == "RBR too high: under-corrected background") {
                countUnderCorrected = countUnderCorrected + 1;
            }
        }

        File.append(roundLog, logPath);

        roundSummary = roundSummary + "\nSummary:\n";
        roundSummary = roundSummary + "RBR too low: over-corrected background: " + countOverCorrected + "\n";
        roundSummary = roundSummary + "Suitable background correction: " + countSuitable + "\n";
        roundSummary = roundSummary + "RBR too high: under-corrected background: " + countUnderCorrected + "\n";

        previousSettingsLabel = settingsLabel;

        continueMessage = roundSummary;
        continueMessage = continueMessage + "\nImages from this round have been saved and the log has been updated.\n";

        continueYes = "Yes - Trial another combination of signal optimisation settings";
        continueNo = "No - I have chosen my signal optimisation settings";

        Dialog.create("Continue signal refinement?");
        Dialog.addMessage(continueMessage);
        Dialog.addChoice(
            "Continue Signal Optimisation?",
            newArray(continueYes, continueNo),
            continueYes
        );
        Dialog.show();

        continueChoice = Dialog.getChoice();
        if (continueChoice == continueNo) {
            keepTesting = 0;
        }
    }

    // Final settings are prefilled with the last tested round to reduce
    // transcription errors; the user can still change any value.
    finalRBR = -1;
    while (!isValidRBR(finalRBR)) {
        Dialog.create("Selected Signal Refinement Settings");
        Dialog.addMessage("Record the final background correction settings selected for signal standardisation.\nValues are prefilled with the last tested round.");
        Dialog.addNumber("Selected rolling ball radius (pixels)", rbr);
        Dialog.addCheckbox("Selected: Sliding paraboloid", slidingParaboloid);
        Dialog.addCheckbox("Selected: Disable smoothing", disableSmoothing);
        Dialog.addChoice("Selected: Apply median filter to reduce noise after background correction?", newArray("Yes", "No"), yesNo(applyMedianRefinement));
        Dialog.show();

        finalRBR = Dialog.getNumber();
        finalSlidingParaboloid = Dialog.getCheckbox();
        finalDisableSmoothing = Dialog.getCheckbox();
        finalNoiseChoice = Dialog.getChoice();

        if (!isValidRBR(finalRBR)) {
            showMessage("Invalid rolling ball radius", "The rolling ball radius must be a number greater than 0.");
        }
    }

    finalApplyMedian = 0;
    if (finalNoiseChoice == "Yes") {
        finalApplyMedian = 1;
    }

    writeSignalRefinementLogFooter(
        logPath,
        finalRBR,
        finalSlidingParaboloid,
        finalDisableSmoothing,
        finalApplyMedian,
        roundCount
    );

    showMessage("Signal Refinement Complete", "Signal refinement completed.\n\nImages and log saved in:\n" + optDir);
}

function createRefinementPreviews(path, imageLabel, optDir, settingsLabel, rbr, slidingParaboloid, disableSmoothing, inputPolarity, previewLUT, applyMedianRefinement) {
    // Creates and saves the processed and binary preview images for one test
    // image and returns their image IDs. Shared by the interactive workflow
    // and headless preview mode.
    open(path);

    getPixelSize(originalUnit, originalPixelWidth, originalPixelHeight, originalVoxelDepth);

    applyBitDepth();

    if (inputPolarity == POLARITY_LIGHT) {
        run("Invert");
    }

    applyBackgroundCorrection(rbr, slidingParaboloid, disableSmoothing);

    if (applyMedianRefinement == 1) {
        run("Median...", "radius=1");
    }

    applyCalibration(originalPixelWidth, originalPixelHeight, originalVoxelDepth, originalUnit);
    applyLUT(previewLUT);

    processedTitle = settingsLabel + "_" + imageLabel + "_processed";
    rename(processedTitle);
    processedID = getImageID();

    applyCalibration(originalPixelWidth, originalPixelHeight, originalVoxelDepth, originalUnit);
    saveAs("Tiff", optDir + processedTitle + ".tif");

    selectImage(processedID);

    binaryTitle = settingsLabel + "_" + imageLabel + "_binary";
    // Duplicate under a temporary title, then rename: original file names may
    // contain characters such as [ ] that ImageJ option strings cannot hold.
    run("Duplicate...", "title=TINA_binary_temp");
    rename(binaryTitle);
    binaryID = getImageID();

    selectImage(binaryID);
    applyCalibration(originalPixelWidth, originalPixelHeight, originalVoxelDepth, originalUnit);
    // Make Binary uses ImageJ's global Black background option (Process >
    // Binary > Options). TINA needs it off for its previews (black signal on
    // white), so the user's settings are saved immediately before and
    // restored immediately after, using ImageJ's saveSettings() and
    // restoreSettings(). No dialog appears in between, so the user's setting
    // cannot be left changed.
    saveSettings();
    setOption("BlackBackground", false);
    run("Make Binary");
    restoreSettings();
    applyCalibration(originalPixelWidth, originalPixelHeight, originalVoxelDepth, originalUnit);
    saveAs("Tiff", optDir + binaryTitle + ".tif");

    return newArray(processedID, binaryID);
}

function processOneSignalRefinementImage(path, imageLabel, optDir, settingsLabel, previousSettingsLabel, rbr, slidingParaboloid, disableSmoothing, inputPolarity, previewLUT, applyMedianRefinement, syncComparisonWindows) {
    previewIDs = createRefinementPreviews(path, imageLabel, optDir, settingsLabel, rbr, slidingParaboloid, disableSmoothing, inputPolarity, previewLUT, applyMedianRefinement);
    processedID = previewIDs[0];
    binaryID = previewIDs[1];

    prevProcessedID = -1;
    prevBinaryID = -1;

    if (previousSettingsLabel != "") {
        previousProcessedPath = optDir + previousSettingsLabel + "_" + imageLabel + "_processed.tif";
        previousBinaryPath = optDir + previousSettingsLabel + "_" + imageLabel + "_binary.tif";

        if (File.exists(previousProcessedPath)) {
            open(previousProcessedPath);
            prevProcessedID = getImageID();
        }

        if (File.exists(previousBinaryPath)) {
            open(previousBinaryPath);
            prevBinaryID = getImageID();
        }
    }

    if (prevProcessedID != -1) {
        selectImage(prevProcessedID);
        run("Enhance Contrast", "saturated=0.35");
    }

    if (prevBinaryID != -1) {
        selectImage(prevBinaryID);
        run("Enhance Contrast", "saturated=0.35");
    }

    selectImage(processedID);
    run("Enhance Contrast", "saturated=0.35");

    selectImage(binaryID);
    run("Enhance Contrast", "saturated=0.35");

    // Restore the original TINA preview presentation. ImageJ tiles the open
    // processed and binary images using its native window sizing, rather than
    // forcing them into fixed cells or applying a custom magnification.
    run("Tile");

    if (syncComparisonWindows == 1) {
        run("Synchronize Windows");
        wait(250);
        positionSynchronizeWindows();
    }

    if (previousSettingsLabel == "") {
        inspectMessage = "Review the processed and binary preview images\n";
        inspectMessage = inspectMessage + "to assess the current background correction.\n\n";
        inspectMessage = inspectMessage + "TIP - For the best comparison:\n";
        inspectMessage = inspectMessage + "[x] Enable Sync Cursor\n";
        inspectMessage = inspectMessage + "[x] Enable Image Coordinates\n";
        inspectMessage = inspectMessage + "[x] Enable Image Scaling\n";
        inspectMessage = inspectMessage + "Then click Synchronize All.\n\n";
        inspectMessage = inspectMessage + "You can then pan and zoom either image while the matching\n";
        inspectMessage = inspectMessage + "region is automatically displayed in the other preview.\n\n";
        inspectMessage = inspectMessage + "When inspection is complete, click OK - Continue to proceed\n";
        inspectMessage = inspectMessage + "to the background correction assessment.";
        showControlledInspectionDialog("Inspect preview images", inspectMessage);
    } else {
        inspectMessage = "Review the previous and current preview images\n";
        inspectMessage = inspectMessage + "to assess the current background correction.\n\n";
        inspectMessage = inspectMessage + "TIP - For the best comparison:\n";
        inspectMessage = inspectMessage + "[x] Enable Sync Cursor\n";
        inspectMessage = inspectMessage + "[x] Enable Image Coordinates\n";
        inspectMessage = inspectMessage + "[x] Enable Image Scaling\n";
        inspectMessage = inspectMessage + "Then click Synchronize All.\n\n";
        inspectMessage = inspectMessage + "You can then pan and zoom any preview while matching\n";
        inspectMessage = inspectMessage + "regions remain automatically aligned.\n\n";
        inspectMessage = inspectMessage + "When inspection is complete, click OK - Continue to proceed\n";
        inspectMessage = inspectMessage + "to the background correction assessment.";
        showControlledInspectionDialog("Inspect current and previous results", inspectMessage);
    }

    Dialog.create("Assess Background Correction");
    rateMessage = "Image: " + imageLabel + "\n\nAssess the suitability of the current background correction setting.\n\nLower RBR values produce stronger background correction. Higher RBR values produce weaker background correction.";
    Dialog.addMessage(rateMessage);
    Dialog.addChoice("Signal refinement assessment", newArray("RBR too low: over-corrected background", "Suitable background correction", "RBR too high: under-corrected background"), "Suitable background correction");
    Dialog.show();

    assessmentResult = Dialog.getChoice();

    // Close the Synchronize Windows controller before closing any preview image.
    // This preserves the original interface and prevents SyncWindows from
    // retaining references to images that are about to be closed.
    if (syncComparisonWindows == 1) {
        closeSynchronizeWindowsSafely();
    }

    if (prevBinaryID != -1) {
        selectImage(prevBinaryID);
        close();
    }

    if (prevProcessedID != -1) {
        selectImage(prevProcessedID);
        close();
    }

    selectImage(binaryID);
    close();

    selectImage(processedID);
    close();

    return assessmentResult;
}

function checkTestImages(imagePaths, imageLabels, inputPolarity) {
    // Opens each test image once (in batch mode, nothing is saved) to confirm
    // it can be opened, is a single plane, and appears to match the selected
    // polarity. Returns a per-image description for the log.
    n = imagePaths.length;
    info = newArray(n);
    problems = "";
    polarityWarnings = "";

    setBatchMode(true);
    for (i = 0; i < n; i++) {
        if (!tryOpenImage(imagePaths[i])) {
            problems = problems + imageLabels[i] + ": could not be opened as an image.\n";
            info[i] = "could not be opened";
            continue;
        }

        info[i] = describeOpenImage();

        if (!isSinglePlane()) {
            problems = problems + imageLabels[i] + ": " + describePlanes() + ". TINA currently supports single-plane images only.\n";
            close();
            continue;
        }

        // Same polarity steps as processing (on this temporary copy only).
        applyBitDepth();
        if (inputPolarity == POLARITY_LIGHT) {
            run("Invert");
        }
        if (appearsOppositePolarity(inputPolarity)) {
            polarityWarnings = polarityWarnings + imageLabels[i] + "\n";
        }
        close();
    }
    setBatchMode(false);

    if (problems != "") {
        exit("Some test images cannot be used:\n\n" + problems + "\nPlease choose different test images and start the Signal Refinement Workflow again.");
    }

    if (polarityWarnings != "") {
        warnChoiceContinue = "Continue with the selected polarity";
        warnChoiceStop = "Stop so I can change the polarity setting";
        Dialog.create("Check image polarity");
        msg = "You selected: " + inputPolarity + ".\n\n";
        msg = msg + "After TINA's polarity step, the background of these test images\n";
        msg = msg + "still appears light (most common pixel value above mid-grey):\n\n";
        msg = msg + polarityWarnings + "\n";
        msg = msg + "This often means the original image polarity setting does not match\n";
        msg = msg + "these images. Background correction assumes a dark background, so a\n";
        msg = msg + "mismatch can remove real signal.\n\n";
        msg = msg + "If you are sure the setting is right (for example, very dense signal),\n";
        msg = msg + "you can continue. This check never changes your images.";
        Dialog.addMessage(msg);
        Dialog.addChoice("What would you like to do?", newArray(warnChoiceStop, warnChoiceContinue), warnChoiceStop);
        Dialog.show();
        if (Dialog.getChoice() == warnChoiceStop) {
            exit("Signal refinement stopped so the original image polarity can be changed.\nNo files were written.");
        }
        for (i = 0; i < n; i++) {
            if (indexOf("\n" + polarityWarnings, "\n" + imageLabels[i] + "\n") != -1) {
                info[i] = info[i] + "; polarity check warning (user chose to continue)";
            }
        }
    }

    return info;
}

function chooseSignalRefinementFolder() {
    // Asks for the output location and warns if the Signal refinement folder
    // already contains TIFF files that could be overwritten.
    while (true) {
        outputBase = getDirectory("Choose or create a folder to save signal refinement outputs");
        if (outputBase == "") {
            exit("No output location selected.");
        }

        optDir = outputBase + "Signal refinement" + File.separator;
        existingTiffs = countTiffFiles(optDir);

        if (existingTiffs == 0) {
            File.makeDirectory(optDir);
            return optDir;
        }

        choiceUse = "Use this folder (files with identical names will be overwritten)";
        choiceOther = "Choose a different folder";
        choiceCancel = "Cancel";
        Dialog.create("Existing signal refinement files");
        Dialog.addMessage("The folder\n" + optDir + "\nalready contains " + existingTiffs + " TIFF file(s) from a previous session.\n\nIf you test the same settings on images with the same names, those files will be replaced.\nPrevious logs are never overwritten (each log filename includes the date and time).");
        Dialog.addChoice("What would you like to do?", newArray(choiceOther, choiceUse, choiceCancel), choiceOther);
        Dialog.show();
        choice = Dialog.getChoice();

        if (choice == choiceUse) {
            return optDir;
        }
        if (choice == choiceCancel) {
            exit("Signal refinement cancelled. No files were written.");
        }
    }
}

// ============================================================================
// WORKFLOW 2: SIGNAL STANDARDISATION
// ============================================================================

function runSignalStandardisationWorkflow() {
    requires("1.53");

    inputDir = getDirectory("Choose folder containing TIFF images for signal standardisation");
    if (inputDir == "") {
        exit("No input folder selected.");
    }

    // The output folder must be different from the input folder so original
    // images can never be overwritten.
    outputDir = "";
    while (outputDir == "") {
        outputDir = getDirectory("Choose output folder for standardised TIFF images (must differ from the input folder)");
        if (outputDir == "") {
            exit("No output folder selected.");
        }
        if (isSameFolder(inputDir, outputDir)) {
            showMessage("Choose a different output folder", "The output folder is the same as the input folder:\n" + inputDir + "\n\nTo protect your original images, TINA requires a separate output folder.\nPlease create or choose a different folder.");
            outputDir = "";
        }
    }

    validSettings = 0;
    groupName = "Group_A";
    extension = "_standardised";
    inputPolarity = POLARITY_DARK;
    outputPolarity = POLARITY_DARK;
    rbr = 50;
    slidingParaboloid = 1;
    disableSmoothing = 0;
    applyMedian = 1;

    while (validSettings == 0) {
        Dialog.create("Signal Standardisation Workflow");
        Dialog.addMessage("Apply selected background correction settings across a full image set using a standardised preprocessing workflow.\nUse the settings recorded in your signal refinement log.");
        Dialog.addString("Experimental group or image set name", groupName);
        Dialog.addString("Output filename suffix", extension);
        Dialog.addChoice("Original image polarity", newArray(POLARITY_DARK, POLARITY_LIGHT), inputPolarity);
        Dialog.addMessage(getPolarityGuidanceText());
        Dialog.addChoice("Output image polarity", newArray(POLARITY_DARK, POLARITY_LIGHT), outputPolarity);
        Dialog.addMessage(getOutputPolarityGuidanceText());
        Dialog.addChoice("Bit depth for processing and output", newArray(BITDEPTH_8BIT, BITDEPTH_KEEP), bitDepthMode);
        Dialog.addMessage(getBitDepthGuidanceText());
        Dialog.addNumber("Rolling ball radius (pixels)", rbr);
        Dialog.addCheckbox("Sliding paraboloid", slidingParaboloid);
        Dialog.addCheckbox("Disable smoothing", disableSmoothing);
        Dialog.addCheckbox("Apply median filter to reduce noise after background correction", applyMedian);
        Dialog.addMessage(getLightBackgroundNoteText());
        Dialog.show();

        groupName = Dialog.getString();
        extension = Dialog.getString();
        inputPolarity = Dialog.getChoice();
        outputPolarity = Dialog.getChoice();
        bitDepthMode = Dialog.getChoice();
        rbr = Dialog.getNumber();
        slidingParaboloid = Dialog.getCheckbox();
        disableSmoothing = Dialog.getCheckbox();
        applyMedian = Dialog.getCheckbox();

        if (isValidRBR(rbr)) {
            validSettings = 1;
        } else {
            showMessage("Invalid rolling ball radius", "The rolling ball radius must be a number greater than 0.\n\nPlease enter the settings again.");
            rbr = 50;
        }
    }

    candidates = getTiffCandidates(inputDir);

    if (candidates.length == 0) {
        exit("No TIFF images (.tif or .tiff) were found in:\n" + inputDir + "\n\nNo files were written.");
    }

    // Warn before overwriting outputs from an earlier run.
    existingOutputs = countExistingOutputs(outputDir, candidates, extension);

    skipExisting = 0;
    if (existingOutputs > 0) {
        choiceSkip = "Skip images that already have an output file";
        choiceOverwrite = "Overwrite existing output files";
        choiceCancel = "Cancel";
        Dialog.create("Existing output files");
        Dialog.addMessage(existingOutputs + " of " + candidates.length + " output file(s) already exist in:\n" + outputDir + "\n\nPrevious logs are never overwritten (each log filename includes the date and time).");
        Dialog.addChoice("What would you like to do?", newArray(choiceSkip, choiceOverwrite, choiceCancel), choiceSkip);
        Dialog.show();
        existingChoice = Dialog.getChoice();
        if (existingChoice == choiceCancel) {
            exit("Signal standardisation cancelled. No files were written.");
        }
        if (existingChoice == choiceSkip) {
            skipExisting = 1;
        }
    }

    summary = runStandardisationCore(inputDir, outputDir, groupName, extension, inputPolarity, outputPolarity, rbr, slidingParaboloid, disableSmoothing, applyMedian, skipExisting);
    showMessage("Signal Standardisation Complete", summary);
}

function runStandardisationCore(inputDir, outputDir, groupName, extension, inputPolarity, outputPolarity, rbr, slidingParaboloid, disableSmoothing, applyMedian, skipExisting) {
    // Processes every eligible TIFF in inputDir and returns a summary string.
    // Shared by the interactive workflow and headless mode, so both run
    // exactly the same processing and logging.
    candidates = getTiffCandidates(inputDir);
    hiddenSkipped = getHiddenTiffs(inputDir);

    startMs = getTime();
    startDateTime = getTimestampString();

    logPath = outputDir + safeFilename(groupName) + "_signal_standardisation_log_" + getFilenameTimestamp() + ".txt";

    // The log header is written before processing starts and each image's
    // outcome is appended as it finishes, so a partial record exists even if
    // the run is interrupted.
    writeSignalStandardisationLogHeader(
        logPath,
        groupName,
        startDateTime,
        inputDir,
        outputDir,
        extension,
        inputPolarity,
        outputPolarity,
        rbr,
        slidingParaboloid,
        disableSmoothing,
        applyMedian,
        candidates.length,
        hiddenSkipped
    );

    processedCount = 0;
    failedCount = 0;
    skippedCount = 0;
    polarityWarningCount = 0;
    failedFiles = "";

    setBatchMode(true);

    for (i = 0; i < candidates.length; i++) {
        filename = candidates[i];
        fullPath = inputDir + filename;
        outputPath = getStandardisedOutputPath(outputDir, filename, extension);
        showProgress(i, candidates.length);
        showStatus("TINA: standardising " + (i + 1) + " of " + candidates.length + ": " + filename);

        if (skipExisting == 1 && File.exists(outputPath)) {
            skippedCount = skippedCount + 1;
            File.append(filename + " | SKIPPED | output file already exists", logPath);
            continue;
        }

        if (headlessMode) {
            print("TINA headless: processing " + filename);
        }
        result = processOneSignalStandardisationImage(
            fullPath,
            outputPath,
            rbr,
            slidingParaboloid,
            disableSmoothing,
            inputPolarity,
            applyMedian,
            outputPolarity
        );

        File.append(filename + " | " + result, logPath);
        if (headlessMode) {
            print("TINA headless: " + filename + " | " + result);
        }

        if (startsWith(result, "OK")) {
            processedCount = processedCount + 1;
            if (indexOf(result, "POLARITY WARNING") != -1) {
                polarityWarningCount = polarityWarningCount + 1;
            }
        } else {
            failedCount = failedCount + 1;
            failedFiles = failedFiles + filename + "\n";
        }
    }

    showProgress(1);
    setBatchMode(false);

    endMs = getTime();
    endDateTime = getTimestampString();
    elapsedSeconds = (endMs - startMs) / 1000;

    writeSignalStandardisationLogFooter(
        logPath,
        endDateTime,
        elapsedSeconds,
        candidates.length,
        processedCount,
        failedCount,
        skippedCount,
        polarityWarningCount,
        hiddenSkipped.length,
        failedFiles
    );

    summary = "Signal standardisation completed.\n\n";
    summary = summary + "TIFF images found: " + candidates.length + "\n";
    summary = summary + "Images processed: " + processedCount + "\n";
    summary = summary + "Images failed or not supported: " + failedCount + "\n";
    summary = summary + "Images skipped (existing output): " + skippedCount + "\n";
    if (hiddenSkipped.length > 0) {
        summary = summary + "Hidden system files ignored: " + hiddenSkipped.length + "\n";
    }
    if (failedCount > 0) {
        summary = summary + "\nFailed images:\n" + failedFiles;
    }
    if (polarityWarningCount > 0) {
        summary = summary + "\n" + polarityWarningCount + " processed image(s) had a polarity warning. Their background still appeared light\nafter TINA's polarity step, which may mean the original polarity setting does not match them.\nThey are listed in the log; please check them before analysis.\n";
    }
    summary = summary + "\nLog saved to:\n" + logPath;
    return summary;
}

function getTiffCandidates(inputDir) {
    // TIFF files in inputDir, excluding hidden files (names starting with ".",
    // e.g. macOS "._image.tif" resource files).
    list = getFileList(inputDir);
    candidates = newArray(0);
    for (i = 0; i < list.length; i++) {
        lower = toLowerCase(list[i]);
        if ((endsWith(lower, ".tif") || endsWith(lower, ".tiff")) && !startsWith(list[i], ".")) {
            candidates = Array.concat(candidates, list[i]);
        }
    }
    return candidates;
}

function getHiddenTiffs(inputDir) {
    list = getFileList(inputDir);
    hidden = newArray(0);
    for (i = 0; i < list.length; i++) {
        lower = toLowerCase(list[i]);
        if ((endsWith(lower, ".tif") || endsWith(lower, ".tiff")) && startsWith(list[i], ".")) {
            hidden = Array.concat(hidden, list[i]);
        }
    }
    return hidden;
}

function countExistingOutputs(outputDir, candidates, extension) {
    existing = 0;
    for (i = 0; i < candidates.length; i++) {
        if (File.exists(getStandardisedOutputPath(outputDir, candidates[i], extension))) {
            existing = existing + 1;
        }
    }
    return existing;
}

function processOneSignalStandardisationImage(path, outputPath, rbr, slidingParaboloid, disableSmoothing, inputPolarity, applyMedian, outputPolarity) {
    // Returns a one-line outcome for the log, beginning with OK, FAILED or
    // NOT SUPPORTED. Images that cannot be processed are recorded rather than
    // stopping the batch.
    if (!tryOpenImage(path)) {
        return "FAILED | could not be opened as an image";
    }

    description = describeOpenImage();

    if (!isSinglePlane()) {
        planes = describePlanes();
        close();
        return "NOT SUPPORTED | " + description + " | " + planes + "; TINA currently supports single-plane images only";
    }

    getPixelSize(originalUnit, originalPixelWidth, originalPixelHeight, originalVoxelDepth);

    applyBitDepth();

    if (inputPolarity == POLARITY_LIGHT) {
        run("Invert");
    }

    // Polarity check: after the step above, the image should have a dark
    // background. This only records a warning; it never changes pixels.
    polarityNote = "";
    if (appearsOppositePolarity(inputPolarity)) {
        polarityNote = " | POLARITY WARNING: background still appears light after polarity step";
    }

    applyBackgroundCorrection(rbr, slidingParaboloid, disableSmoothing);

    if (applyMedian == 1) {
        run("Median...", "radius=1");
    }

    run("Grays");

    // At this point every image has a dark background (TINA inverts
    // light-background input before correction). Output polarity is applied
    // deterministically from that known state, so every image in the batch is
    // treated identically.
    outputInverted = "No";
    if (outputPolarity == POLARITY_LIGHT) {
        run("Invert");
        outputInverted = "Yes";
    }

    applyCalibration(originalPixelWidth, originalPixelHeight, originalVoxelDepth, originalUnit);

    outputBitDepth = "" + bitDepth() + "-bit";

    saveAs("Tiff", outputPath);
    close();

    if (!File.exists(outputPath)) {
        return "FAILED | " + description + " | output file was not written";
    }

    return "OK | " + description + " | output bit depth: " + outputBitDepth + " | output inverted: " + outputInverted + polarityNote;
}

function buildSettingsLabel(rbr, slidingParaboloid, disableSmoothing, applyMedianRefinement) {
    // Filename label describing one combination of tested settings.
    settingsLabel = "RBR-" + cleanNumberForFilename(rbr) + "_settings";
    anySettingTicked = 0;

    if (slidingParaboloid == 1) {
        settingsLabel = settingsLabel + "-SlidingParaboloid";
        anySettingTicked = 1;
    }

    if (disableSmoothing == 1) {
        settingsLabel = settingsLabel + "-DisableSmoothing";
        anySettingTicked = 1;
    }

    if (anySettingTicked == 0) {
        settingsLabel = settingsLabel + "-None";
    }

    if (applyMedianRefinement == 1) {
        settingsLabel = settingsLabel + "_MedianFilterNoiseReduction-Yes";
    } else {
        settingsLabel = settingsLabel + "_MedianFilterNoiseReduction-No";
    }

    settingsLabel = safeFilename(settingsLabel);
    return settingsLabel;
}

function getStandardisedOutputPath(outputDir, filename, extension) {
    // Keeps the original file name and adds the TINA suffix.
    return outputDir + stripExtension(filename) + extension + ".tif";
}

// ============================================================================
// HEADLESS MODE (no dialogs; used for automated testing and scripting)
// ============================================================================
//
// Run with an argument string of key=value pairs (use [ ] around values that
// contain spaces), for example:
//   runMacro("/path/TINA_v1.1.0.ijm", "mode=standardise input=[/in/] output=[/out/] rbr=50");
//
// Keys (defaults in brackets):
//   mode        standardise | preview   (required)
//   input       input folder            (required)
//   output      output folder           (required; must differ from input)
//   group       group name              [Group_A]
//   inpolarity  dark | light            [dark]
//   bitdepth    8bit | keep             [8bit]
//   rbr         rolling ball radius     [50]
//   sliding     true | false            [true]
//   disable     true | false            [false]   (disable smoothing)
//   median      true | false            [true]
// standardise only:
//   suffix      output filename suffix  [_standardised]
//   outpolarity dark | light            [dark]
//   existing    skip | overwrite | stop [stop]    (when outputs already exist)
// preview only (creates the Signal Refinement processed and binary previews
// for every TIFF in the input folder, in output/Signal refinement/):
//   lut         preview LUT             [Fire]
//
// Results and errors are written with print() (stdout in -batch mode).
// Errors start with "TINA ERROR:"; a finished run prints "TINA DONE".

function runHeadless(args) {
    headlessMode = true;
    print("TINA headless: start (" + args + ")");
    mode = getHeadlessOption(args, "mode", "");
    inputDir = getHeadlessOption(args, "input", "");
    outputDir = getHeadlessOption(args, "output", "");

    if (mode != "standardise" && mode != "preview") {
        print("TINA ERROR: mode must be 'standardise' or 'preview'.");
        return;
    }
    if (inputDir == "" || !File.isDirectory(inputDir)) {
        print("TINA ERROR: input folder not found: " + inputDir);
        return;
    }
    if (outputDir == "") {
        print("TINA ERROR: output folder not given.");
        return;
    }
    inputDir = ensureTrailingSeparator(inputDir);
    outputDir = ensureTrailingSeparator(outputDir);
    if (isSameFolder(inputDir, outputDir)) {
        print("TINA ERROR: the output folder must differ from the input folder. No files were written.");
        return;
    }
    if (!File.isDirectory(outputDir)) {
        File.makeDirectory(outputDir);
    }

    groupName = getHeadlessOption(args, "group", "Group_A");
    inputPolarity = headlessPolarity(getHeadlessOption(args, "inpolarity", "dark"));
    bitDepthMode = BITDEPTH_8BIT;
    if (toLowerCase(getHeadlessOption(args, "bitdepth", "8bit")) == "keep") {
        bitDepthMode = BITDEPTH_KEEP;
    }
    rbr = parseFloat(getHeadlessOption(args, "rbr", "50"));
    if (!isValidRBR(rbr)) {
        print("TINA ERROR: rbr must be a number greater than 0.");
        return;
    }
    slidingParaboloid = headlessBoolean(getHeadlessOption(args, "sliding", "true"));
    disableSmoothing = headlessBoolean(getHeadlessOption(args, "disable", "false"));
    applyMedian = headlessBoolean(getHeadlessOption(args, "median", "true"));

    candidates = getTiffCandidates(inputDir);
    if (candidates.length == 0) {
        print("TINA ERROR: no TIFF images found in " + inputDir + ". No files were written.");
        return;
    }

    if (mode == "standardise") {
        extension = getHeadlessOption(args, "suffix", "_standardised");
        outputPolarity = headlessPolarity(getHeadlessOption(args, "outpolarity", "dark"));
        existingMode = toLowerCase(getHeadlessOption(args, "existing", "stop"));

        skipExisting = 0;
        if (countExistingOutputs(outputDir, candidates, extension) > 0) {
            if (existingMode == "skip") {
                skipExisting = 1;
            } else if (existingMode != "overwrite") {
                print("TINA ERROR: output files already exist in " + outputDir + ". Use existing=skip or existing=overwrite. No files were written.");
                return;
            }
        }

        summary = runStandardisationCore(inputDir, outputDir, groupName, extension, inputPolarity, outputPolarity, rbr, slidingParaboloid, disableSmoothing, applyMedian, skipExisting);
        print(summary);
    } else {
        previewLUT = getHeadlessOption(args, "lut", "Fire");
        optDir = outputDir + "Signal refinement" + File.separator;
        File.makeDirectory(optDir);
        settingsLabel = buildSettingsLabel(rbr, slidingParaboloid, disableSmoothing, applyMedian);

        paths = newArray(candidates.length);
        for (i = 0; i < candidates.length; i++) {
            paths[i] = inputDir + candidates[i];
        }
        labels = makeUniqueImageLabels(paths);

        setBatchMode(true);
        for (i = 0; i < paths.length; i++) {
            if (!tryOpenImage(paths[i])) {
                print("TINA preview: " + candidates[i] + " | FAILED | could not be opened as an image");
                continue;
            }
            singlePlane = isSinglePlane();
            close();
            if (!singlePlane) {
                print("TINA preview: " + candidates[i] + " | NOT SUPPORTED | multi-plane image");
                continue;
            }
            previewIDs = createRefinementPreviews(paths[i], labels[i], optDir, settingsLabel, rbr, slidingParaboloid, disableSmoothing, inputPolarity, previewLUT, applyMedian);
            selectImage(previewIDs[1]);
            close();
            selectImage(previewIDs[0]);
            close();
            print("TINA preview: " + candidates[i] + " | OK | " + settingsLabel + "_" + labels[i]);
        }
        setBatchMode(false);
    }

    print("TINA DONE");
}

function getHeadlessOption(args, key, defaultValue) {
    // ImageJ's own options parser: handles key=value and key=[value with spaces].
    value = call("ij.Macro.getValue", args, key, defaultValue);
    return value;
}

function headlessPolarity(value) {
    if (toLowerCase(value) == "light") {
        return POLARITY_LIGHT;
    }
    return POLARITY_DARK;
}

function headlessBoolean(value) {
    value = toLowerCase(value);
    if (value == "true" || value == "yes" || value == "1") {
        return 1;
    }
    return 0;
}

function ensureTrailingSeparator(path) {
    if (endsWith(path, "/") || endsWith(path, "\\")) {
        return path;
    }
    return path + File.separator;
}

// ============================================================================
// SHARED FUNCTIONS
// ============================================================================

function getPolarityGuidanceText() {
    text = "Polarity guide: choose 'Dark background with bright signal' for most fluorescence images.\n";
    text = text + "Choose 'Light background with dark signal' for brightfield, DAB or H&E style images.\n";
    text = text + "Light-background images are inverted first, so every image has a dark background before correction.";
    return text;
}

function getOutputPolarityGuidanceText() {
    text = "Output polarity: the polarity your saved images should have. Choose 'Dark background with bright signal'\n";
    text = text + "unless your downstream analysis needs light-background images.";
    return text;
}

function getBitDepthGuidanceText() {
    text = "Bit depth: 'Convert to 8-bit' uses ImageJ's Image > Type > 8-bit. 'Keep original bit depth' processes\n";
    text = text + "8-bit, 16-bit and 32-bit images at their original bit depth. TINA never converts to a higher bit depth.\n";
    text = text + "RGB colour images are always converted to 8-bit greyscale.";
    return text;
}

function applyBitDepth() {
    // Converts the active image down to 8-bit when selected (and always for
    // RGB, which must become greyscale). Never converts to a higher bit depth.
    if (bitDepthMode == BITDEPTH_8BIT || bitDepth() == 24) {
        if (bitDepth() != 8) {
            run("8-bit");
        }
    }
}

function getLightBackgroundNoteText() {
    text = "Note: there is no separate 'Light background' option. TINA handles light-background images\n";
    text = text + "through the original image polarity setting above, so correction always runs on a dark background.";
    return text;
}

function tryOpenImage(path) {
    // Opens an image without stopping the macro if the file cannot be read.
    // ImageJ's redirectErrorMessages() sends the next error to the Log window
    // instead of aborting. Returns true if a new image was opened.
    before = nImages;
    call("ij.IJ.redirectErrorMessages");
    open(path);
    if (nImages > before) {
        return true;
    }
    return false;
}

function isSinglePlane() {
    getDimensions(width, height, channels, slices, frames);
    if (nSlices == 1 && channels == 1 && slices == 1 && frames == 1) {
        return true;
    }
    return false;
}

function describePlanes() {
    getDimensions(width, height, channels, slices, frames);
    return "multi-plane image (channels=" + channels + ", slices=" + slices + ", frames=" + frames + ")";
}

function describeOpenImage() {
    getDimensions(width, height, channels, slices, frames);
    typeText = "" + bitDepth() + "-bit";
    if (bitDepth() == 24) {
        typeText = "RGB";
    }
    return typeText + ", " + width + "x" + height + " px";
}

function appearsOppositePolarity(inputPolarity) {
    // Called on the active image after TINA's polarity step, when the image is
    // expected to have a dark background. The most common pixel value (mode)
    // is used as a proxy for the background level and compared with the
    // midpoint of the image's own intensity range, so the check works for
    // 8-bit, 16-bit and 32-bit images.
    getRawStatistics(nPixels, mean, min, max);
    if (max <= min) {
        return false;
    }
    return (getValue("Mode") > (min + max) / 2);
}

function isValidRBR(value) {
    if (isNaN(value)) {
        return false;
    }
    if (value <= 0) {
        return false;
    }
    return true;
}

function isSameFolder(a, b) {
    a = normaliseFolderPath(a);
    b = normaliseFolderPath(b);
    // (A string comparison cannot be returned directly in the macro language.)
    if (toLowerCase(a) == toLowerCase(b)) {
        return true;
    }
    return false;
}

function normaliseFolderPath(p) {
    p = replace(p, "\\", "/");
    if (!endsWith(p, "/")) {
        p = p + "/";
    }
    return p;
}

function countTiffFiles(dir) {
    if (!File.isDirectory(dir)) {
        return 0;
    }
    files = getFileList(dir);
    count = 0;
    for (i = 0; i < files.length; i++) {
        lower = toLowerCase(files[i]);
        if (endsWith(lower, ".tif") || endsWith(lower, ".tiff")) {
            count = count + 1;
        }
    }
    return count;
}

function makeUniqueImageLabels(paths) {
    n = paths.length;
    labels = newArray(n);
    for (i = 0; i < n; i++) {
        base = getBaseNameFromPath(paths[i]);
        label = base;
        suffix = 2;
        unique = false;
        while (!unique) {
            unique = true;
            for (j = 0; j < i; j++) {
                if (toLowerCase(labels[j]) == toLowerCase(label)) {
                    unique = false;
                }
            }
            if (!unique) {
                label = base + "_" + suffix;
                suffix = suffix + 1;
            }
        }
        labels[i] = label;
    }
    return labels;
}

function getEnvironmentLogText() {
    text = "Software environment\n";
    text = text + "--------------------\n";
    text = text + "ImageJ version: " + getVersion() + "\n";
    text = text + "Java version: " + getInfo("java.version") + "\n";
    text = text + "Operating system: " + getInfo("os.name") + " " + getInfo("os.version") + "\n";
    text = text + "8-bit conversion 'Scale when converting' (Edit > Options > Conversions): " + call("ij.process.ImageConverter.getDoScaling") + "\n\n";
    return text;
}

function positionSynchronizeWindows() {
    script = "var WM=Packages.ij.WindowManager;";
    script = script + "var GE=Packages.java.awt.GraphicsEnvironment;";
    script = script + "var b=GE.getLocalGraphicsEnvironment().getMaximumWindowBounds();";
    script = script + "var gap=10; var sw=WM.getWindow('Synchronize Windows');";
    script = script + "if(sw!=null){var swW=Math.min(860,Math.floor(b.width*0.55)); var swH=225;";
    script = script + "sw.setBounds(b.x+gap,b.y+b.height-swH-gap,swW,swH); sw.validate(); sw.toFront();}";
    eval("script", script);
    wait(150);
}

function showControlledInspectionDialog(dialogTitle, dialogMessage) {
    // Non-blocking ImageJ dialog: images and Synchronize Windows remain usable.
    // Short wrapped lines, ASCII markers and an explicit button label keep the
    // instructions readable and fully on-screen.
    safeTitle = replace(dialogTitle, "\"", "'");
    safeMessage = replace(dialogMessage, "\"", "'");
    safeMessage = replace(safeMessage, "\n", "\\n");

    script = "var GD=Packages.ij.gui.NonBlockingGenericDialog;";
    script = script + "var GE=Packages.java.awt.GraphicsEnvironment;";
    script = script + "var b=GE.getLocalGraphicsEnvironment().getMaximumWindowBounds();";
    script = script + "var gd=new GD('" + safeTitle + "');";
    script = script + "gd.addMessage('" + safeMessage + "');";
    script = script + "gd.setOKLabel('OK - Continue');";
    script = script + "gd.hideCancelButton();";
    script = script + "gd.pack();";
    script = script + "var x=b.x+b.width-gd.getWidth()-15;";
    script = script + "var y=b.y+b.height-gd.getHeight()-15;";
    script = script + "gd.setLocation(Math.max(b.x+15,x),Math.max(b.y+15,y));";
    script = script + "gd.showDialog();";
    eval("script", script);
}

function closeSynchronizeWindowsSafely() {
    if (isOpen("Synchronize Windows")) {
        selectWindow("Synchronize Windows");
        run("Close");
        wait(150);
    }
}

function applyBackgroundCorrection(rbr, slidingParaboloid, disableSmoothing) {
    // TINA converts every image to dark background before this step, so the
    // Subtract Background "light" option is never used.
    options = "rolling=" + rbr;

    if (slidingParaboloid == 1) {
        options = options + " sliding";
    }

    if (disableSmoothing == 1) {
        options = options + " disable";
    }

    // FIJI/ImageJ command name retained for functionality.
    run("Subtract Background...", options);
}

function applyCalibration(pixelWidth, pixelHeight, voxelDepth, unit) {
    setVoxelSize(pixelWidth, pixelHeight, voxelDepth, unit);
}

function applyLUT(lutName) {
    if (lutName == "Fire") {
        run("Fire");
    } else if (lutName == "Grays") {
        run("Grays");
    } else if (lutName == "Green") {
        run("Green");
    } else if (lutName == "Cyan") {
        run("Cyan");
    } else if (lutName == "Magenta") {
        run("Magenta");
    } else if (lutName == "Red") {
        run("Red");
    } else if (lutName == "Blue") {
        run("Blue");
    } else {
        run("Fire");
    }
}

function writeSignalRefinementLogHeader(logPath, groupName, runTimestamp, inputPolarity, previewLUT, numTestImages, outputBase, optDir, imagePaths, imageLabels, imageInfo) {
    text = "TINA Signal Refinement Log\n";
    text = text + "==========================\n\n";
    text = text + "Software name: TINA\n";
    text = text + "Description: A workflow for microscopy image optimisation and batch preprocessing prior to quantitative analysis.\n";
    text = text + "Version: " + TINA_VERSION + "\n";
    text = text + "Experimental group or image set name: " + groupName + "\n";
    text = text + "Start date/time: " + runTimestamp + "\n";
    text = text + "Original image polarity: " + inputPolarity + "\n";
    text = text + "Bit depth for processing: " + bitDepthMode + "\n";
    text = text + "Preview LUT: " + previewLUT + "\n";
    text = text + "Calibration metadata: Pixel width, pixel height, voxel depth, and unit were preserved from the original image where available.\n";
    text = text + "Output base folder: " + outputBase + "\n";
    text = text + "Signal refinement folder: " + optDir + "\n\n";

    text = text + getEnvironmentLogText();

    text = text + "Test images\n";
    text = text + "-----------\n";
    text = text + "Number of test images used: " + numTestImages + "\n";
    for (i = 0; i < imagePaths.length; i++) {
        text = text + (i + 1) + ". " + imageLabels[i] + " | " + imageInfo[i] + " | " + imagePaths[i] + "\n";
    }
    text = text + "\n";

    text = text + "Processing workflow used for preview images\n";
    text = text + "-------------------------------------------\n";
    text = text + "1. Open manually selected TIFF image.\n";
    text = text + "2. Record original image calibration metadata.\n";
    text = text + "3. If 'Convert to 8-bit' was selected (or the image is RGB), convert to 8-bit (Image > Type > 8-bit); otherwise keep the original bit depth. Never converted to a higher bit depth.\n";
    text = text + "4. Invert if the original image polarity is light background with dark signal.\n";
    text = text + "5. Apply ImageJ/FIJI Subtract Background (rolling ball radius and options as listed; the 'light background' option is not used).\n";
    text = text + "6. Apply median filter radius 1 for noise reduction if selected.\n";
    text = text + "7. Reapply original calibration metadata.\n";
    text = text + "8. Save processed preview TIFF.\n";
    text = text + "9. Duplicate processed image.\n";
    text = text + "10. Convert duplicate to binary using Make Binary (ImageJ default thresholding; Black background option off for this step only; the user's setting is restored afterwards).\n";
    text = text + "11. Reapply original calibration metadata.\n";
    text = text + "12. Save binary preview TIFF.\n\n";

    text = text + "Assessment guide\n";
    text = text + "----------------\n";
    text = text + "RBR too low: over-corrected background means the rolling ball radius was too low and may have removed too much background or biological signal.\n";
    text = text + "Suitable background correction means the background correction setting was appropriate for the image.\n";
    text = text + "RBR too high: under-corrected background means the rolling ball radius was too high and may have left residual background or noise.\n\n";

    text = text + "Tested settings and per-image assessments\n";
    text = text + "-----------------------------------------\n";

    File.saveString(text, logPath);
}

function writeSignalRefinementLogFooter(logPath, finalRBR, finalSlidingParaboloid, finalDisableSmoothing, finalApplyMedian, roundCount) {
    text = "\nSelected background correction settings\n";
    text = text + "---------------------------------------\n";
    text = text + "Number of signal refinement rounds tested: " + roundCount + "\n";
    text = text + "Selected rolling ball radius: " + finalRBR + "\n";
    text = text + "Sliding paraboloid: " + yesNo(finalSlidingParaboloid) + "\n";
    text = text + "Disable smoothing: " + yesNo(finalDisableSmoothing) + "\n";
    text = text + "Median filter for noise reduction after background correction: " + yesNo(finalApplyMedian) + "\n";
    text = text + "End date/time: " + getTimestampString() + "\n";
    text = text + "Completion status: Completed. Final settings recorded.\n";

    File.append(text, logPath);
}

function writeSignalStandardisationLogHeader(logPath, groupName, startDateTime, inputDir, outputDir, extension, inputPolarity, outputPolarity, rbr, slidingParaboloid, disableSmoothing, applyMedian, candidateCount, hiddenSkipped) {
    text = "TINA Signal Standardisation Log\n";
    text = text + "===============================\n\n";
    text = text + "Software name: TINA\n";
    text = text + "Description: A workflow for microscopy image optimisation and batch preprocessing prior to quantitative analysis.\n";
    text = text + "Version: " + TINA_VERSION + "\n";
    text = text + "Experimental group or image set name: " + groupName + "\n";
    text = text + "Start date/time: " + startDateTime + "\n\n";

    text = text + "Input folder: " + inputDir + "\n";
    text = text + "Output folder: " + outputDir + "\n";
    text = text + "Output filename suffix: " + extension + "\n\n";

    text = text + "Original image polarity: " + inputPolarity + "\n";
    text = text + "Output image polarity: " + outputPolarity + "\n";
    text = text + "Bit depth for processing and output: " + bitDepthMode + "\n";
    text = text + "Rolling ball radius: " + rbr + "\n";
    text = text + "Sliding paraboloid: " + yesNo(slidingParaboloid) + "\n";
    text = text + "Disable smoothing: " + yesNo(disableSmoothing) + "\n";
    text = text + "Median filter for noise reduction after background correction: " + yesNo(applyMedian) + "\n";
    text = text + "Calibration metadata: Pixel width, pixel height, voxel depth, and unit were preserved from the original image where available.\n\n";

    text = text + getEnvironmentLogText();

    text = text + "Processing workflow used for signal standardisation\n";
    text = text + "--------------------------------------------------\n";
    text = text + "1. Open TIFF image.\n";
    text = text + "2. Record original image calibration metadata.\n";
    text = text + "3. If 'Convert to 8-bit' was selected (or the image is RGB), convert to 8-bit (Image > Type > 8-bit); otherwise keep the original bit depth. Never converted to a higher bit depth.\n";
    text = text + "4. Invert if the original image polarity is light background with dark signal.\n";
    text = text + "5. Apply ImageJ/FIJI Subtract Background (rolling ball radius and options as listed; the 'light background' option is not used).\n";
    text = text + "6. Apply median filter radius 1 for noise reduction if selected.\n";
    text = text + "7. Convert image display to Grays LUT.\n";
    text = text + "8. Invert if the output image polarity is light background with dark signal (every image has a dark background at this point).\n";
    text = text + "9. Reapply original calibration metadata.\n";
    text = text + "10. Save standardised TIFF image.\n";
    text = text + "Multi-plane images (stacks, multichannel, time series) are not processed and are listed as NOT SUPPORTED.\n";
    text = text + "A POLARITY WARNING means the image's most common pixel value was above the midpoint of its intensity range after step 4; it is a flag for checking only and does not change processing.\n\n";

    text = text + "TIFF images found: " + candidateCount + "\n";
    if (hiddenSkipped.length > 0) {
        text = text + "Hidden system files ignored (names starting with '.'):\n";
        for (i = 0; i < hiddenSkipped.length; i++) {
            text = text + "    " + hiddenSkipped[i] + "\n";
        }
    }
    text = text + "\n";

    text = text + "Per-image results (filename | outcome | image type | details)\n";
    text = text + "-------------------------------------------------------------\n";

    File.saveString(text, logPath);
}

function writeSignalStandardisationLogFooter(logPath, endDateTime, elapsedSeconds, candidateCount, processedCount, failedCount, skippedCount, polarityWarningCount, hiddenCount, failedFiles) {
    text = "\nSummary\n";
    text = text + "-------\n";
    text = text + "End date/time: " + endDateTime + "\n";
    text = text + "Total time to complete: " + elapsedSeconds + " seconds\n";
    text = text + "TIFF images found: " + candidateCount + "\n";
    text = text + "Number of images processed: " + processedCount + "\n";
    text = text + "Number of images failed or not supported: " + failedCount + "\n";
    text = text + "Number of images skipped (existing output): " + skippedCount + "\n";
    text = text + "Number of processed images with a polarity warning: " + polarityWarningCount + "\n";
    text = text + "Number of hidden system files ignored: " + hiddenCount + "\n";

    if (failedCount == 0) {
        text = text + "Completion status: Completed successfully.\n";
    } else {
        text = text + "Completion status: Completed with errors.\n";
        text = text + "Failed or unsupported filenames:\n" + failedFiles;
    }

    File.append(text, logPath);
}

function getTimestampString() {
    parts = getTimestampParts();
    return parts[0] + "-" + parts[1] + "-" + parts[2] + " " + parts[3] + ":" + parts[4] + ":" + parts[5];
}

function getFilenameTimestamp() {
    parts = getTimestampParts();
    return parts[0] + parts[1] + parts[2] + "-" + parts[3] + parts[4] + parts[5];
}

function getTimestampParts() {
    // Year, month, day, hour, minute, second as zero-padded strings.
    getDateAndTime(year, month, dayOfWeek, dayOfMonth, hour, minute, second, msec);
    month = month + 1;
    values = newArray(year, month, dayOfMonth, hour, minute, second);
    parts = newArray(6);
    for (i = 0; i < 6; i++) {
        text = "" + values[i];
        if (values[i] < 10) {
            text = "0" + text;
        }
        parts[i] = text;
    }
    return parts;
}

function getBaseNameFromPath(path) {
    slash = lastIndexOf(path, File.separator);

    if (slash == -1) {
        slash = lastIndexOf(path, "/");
    }

    filename = path;

    if (slash != -1) {
        filename = substring(path, slash + 1);
    }

    // Original name without its extension (kept as-is so outputs can be
    // matched back to their source files).
    filename = stripExtension(filename);

    return filename;
}

function stripExtension(filename) {
    dot = lastIndexOf(filename, ".");

    if (dot == -1) {
        return filename;
    }

    shortName = substring(filename, 0, dot);
    return shortName;
}

function safeFilename(text) {
    text = replace(text, " ", "_");
    text = replace(text, "/", "_");
    text = replace(text, "\\", "_");
    text = replace(text, ":", "_");
    text = replace(text, "*", "_");
    text = replace(text, "?", "_");
    text = replace(text, "\"", "_");
    text = replace(text, "<", "_");
    text = replace(text, ">", "_");
    text = replace(text, "|", "_");
    text = replace(text, "(", "_");
    text = replace(text, ")", "_");
    text = replace(text, "[", "_");
    text = replace(text, "]", "_");

    return text;
}

function cleanNumberForFilename(numberValue) {
    s = "" + numberValue;
    s = replace(s, ".", "p");
    return s;
}

function yesNo(value) {
    if (value == 1) {
        return "Yes";
    }

    return "No";
}
