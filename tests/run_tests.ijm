// ============================================================================
// TINA automated tests
//
// Checks that TINA's headless mode gives pixel-identical results to running
// the same ImageJ commands by hand, and checks logging, failure handling,
// overwrite protection, polarity, bit depth handling and the Black background
// setting.
//
// Run (ImageJ/FIJI, batch mode):
//   ImageJ -batch tests/run_tests.ijm "tina=[/path/to/TINA_vX.Y.Z.ijm] work=[/tmp/tina_work/]"
//
// Results are printed and written to <work>/test_results.txt. The last line is
// "RESULT: PASS" or "RESULT: FAIL".
// ============================================================================

var passes = 0;
var failures = 0;
var report = "";
var RBR = 25;
var tinaPath = "";

args = getArgument();
tinaPath = call("ij.Macro.getValue", args, "tina", "");
work = call("ij.Macro.getValue", args, "work", "");
if (tinaPath == "" || work == "") {
    exit("Usage: tina=[path to TINA macro] work=[empty working folder]");
}
if (!endsWith(work, "/")) {
    work = work + "/";
}

setBatchMode(true);
File.makeDirectory(work);
note("ImageJ " + getVersion() + ", Java " + getInfo("java.version") + ", TINA file " + tinaPath);

// ---------------------------------------------------------------------------
// Test images
// ---------------------------------------------------------------------------
inDark = work + "in_dark/";
inLight = work + "in_light/";
inKeep = work + "in_keep/";
inPreview = work + "in_preview/";
File.makeDirectory(inDark);
File.makeDirectory(inLight);
File.makeDirectory(inKeep);
File.makeDirectory(inPreview);

makeDark8(inDark + "dark8.tif");
makeDark16(inDark + "dark16.tif");
makeRGB(inDark + "rgb.tif");
makeStack(inDark + "stack.tif");
File.saveString("this is not an image", inDark + "corrupt.tif");
File.saveString("macOS resource fork stand-in", inDark + "._dark8.tif");

makeLight8(inLight + "light8.tif");

makeDark16(inKeep + "dark16.tif");
makeDark8(inKeep + "dark8.tif");
makeRGB(inKeep + "rgb.tif");

makeDark8(inPreview + "dark8.tif");

// ---------------------------------------------------------------------------
// 1. Standardisation, dark input, 8-bit, mixed folder
// ---------------------------------------------------------------------------
section("1. Standardisation: dark input, convert to 8-bit");
outA = work + "out_A/";
runTina("mode=standardise input=[" + inDark + "] output=[" + outA + "] group=TestA suffix=_std inpolarity=dark outpolarity=dark bitdepth=8bit rbr=" + RBR + " sliding=true disable=false median=true existing=stop");

check("dark8 output exists", File.exists(outA + "dark8_std.tif"));
check("dark16 output exists", File.exists(outA + "dark16_std.tif"));
check("rgb output exists", File.exists(outA + "rgb_std.tif"));
check("no output for stack", !File.exists(outA + "stack_std.tif"));
check("no output for corrupt file", !File.exists(outA + "corrupt_std.tif"));
check("no output for hidden file", !File.exists(outA + "._dark8_std.tif"));

compareToManual("dark8 equals manual steps", outA + "dark8_std.tif", inDark + "dark8.tif", true, false, true, false, true, false);
compareToManual("dark16 equals manual steps", outA + "dark16_std.tif", inDark + "dark16.tif", true, false, true, false, true, false);
compareToManual("rgb equals manual steps", outA + "rgb_std.tif", inDark + "rgb.tif", true, false, true, false, true, false);
checkCalibration("dark8 calibration preserved", outA + "dark8_std.tif");

logsA = findLogs(outA, "TestA_signal_standardisation_log_");
checkEq("exactly one log written", logsA.length, 1);
if (logsA.length > 0) {
    logA = File.openAsString(outA + logsA[0]);
    checkContains("log records corrupt file as FAILED", logA, "corrupt.tif | FAILED");
    checkContains("log records stack as NOT SUPPORTED", logA, "stack.tif | NOT SUPPORTED");
    // ImageJ's getFileList() already leaves out hidden files, so the hidden
    // file must simply not appear as a processed or failed image.
    checkNotContains("hidden file is not processed or failed", logA, "._dark8.tif |");
    checkContains("log counts 3 processed", logA, "Number of images processed: 3");
    checkContains("log counts 2 failed", logA, "Number of images failed or not supported: 2");
    checkContains("log status completed with errors", logA, "Completion status: Completed with errors.");
    checkContains("log records ImageJ version", logA, "ImageJ version: " + getVersion());
    checkContains("log records 8-bit scaling setting", logA, "Scale when converting");
    checkContains("log records bit depth choice", logA, "Bit depth for processing and output: Convert to 8-bit");
    checkNotContains("no polarity warning for correctly set dark images", logA, "| POLARITY WARNING");
}

// ---------------------------------------------------------------------------
// 2. Overwrite protection
// ---------------------------------------------------------------------------
section("2. Overwrite protection");
before = getFileList(outA);
runTina("mode=standardise input=[" + inDark + "] output=[" + outA + "] group=TestA suffix=_std rbr=" + RBR + " existing=stop");
after = getFileList(outA);
checkEq("existing=stop writes nothing when outputs exist", after.length, before.length);

wait(1100); // log filenames are timestamped to the second
runTina("mode=standardise input=[" + inDark + "] output=[" + outA + "] group=TestA suffix=_std rbr=" + RBR + " existing=skip");
logsA2 = findLogs(outA, "TestA_signal_standardisation_log_");
checkEq("existing=skip writes a new log and keeps the old one", logsA2.length, 2);
if (logsA2.length == 2) {
    newest = File.openAsString(outA + logsA2[1]);
    checkContains("skipped images are logged", newest, "dark8.tif | SKIPPED");
}

inBefore = getFileList(inDark);
runTina("mode=standardise input=[" + inDark + "] output=[" + inDark + "] group=Same suffix= rbr=" + RBR + " existing=overwrite");
inAfter = getFileList(inDark);
checkEq("same input and output folder is refused", inAfter.length, inBefore.length);

// ---------------------------------------------------------------------------
// 3. Polarity
// ---------------------------------------------------------------------------
section("3. Polarity");
outL1 = work + "out_light_to_light/";
runTina("mode=standardise input=[" + inLight + "] output=[" + outL1 + "] group=TestL suffix=_std inpolarity=light outpolarity=light rbr=" + RBR + " sliding=true disable=false median=true");
compareToManual("light in, light out equals manual steps", outL1 + "light8_std.tif", inLight + "light8.tif", true, true, true, false, true, true);

outL2 = work + "out_light_to_dark/";
runTina("mode=standardise input=[" + inLight + "] output=[" + outL2 + "] group=TestL suffix=_std inpolarity=light outpolarity=dark rbr=" + RBR + " sliding=true disable=false median=true");
compareToManual("light in, dark out equals manual steps", outL2 + "light8_std.tif", inLight + "light8.tif", true, true, true, false, true, false);

outL3 = work + "out_light_as_dark/";
runTina("mode=standardise input=[" + inLight + "] output=[" + outL3 + "] group=TestW suffix=_std inpolarity=dark outpolarity=dark rbr=" + RBR);
logsW = findLogs(outL3, "TestW_signal_standardisation_log_");
if (logsW.length > 0) {
    checkContains("polarity warning for light image run as dark", File.openAsString(outL3 + logsW[0]), "light8.tif | OK | 8-bit, 200x150 px | output bit depth: 8-bit | output inverted: No | POLARITY WARNING");
} else {
    check("polarity warning log written", false);
}

// ---------------------------------------------------------------------------
// 4. Keep original bit depth
// ---------------------------------------------------------------------------
section("4. Keep original bit depth");
outK = work + "out_keep/";
runTina("mode=standardise input=[" + inKeep + "] output=[" + outK + "] group=TestK suffix=_std inpolarity=dark outpolarity=dark bitdepth=keep rbr=" + RBR + " sliding=false disable=true median=false");
checkBitDepth("16-bit input stays 16-bit", outK + "dark16_std.tif", 16);
checkBitDepth("8-bit input stays 8-bit", outK + "dark8_std.tif", 8);
checkBitDepth("RGB input becomes 8-bit", outK + "rgb_std.tif", 8);
compareToManual("16-bit kept equals manual steps", outK + "dark16_std.tif", inKeep + "dark16.tif", false, false, false, true, false, false);

// ---------------------------------------------------------------------------
// 5. Preview mode and the Black background setting
// ---------------------------------------------------------------------------
section("5. Signal Refinement previews and Black background setting");
setOption("BlackBackground", true);
outP = work + "out_preview/";
runTina("mode=preview input=[" + inPreview + "] output=[" + outP + "] rbr=" + RBR + " sliding=true disable=false median=true bitdepth=8bit lut=Fire");
label = "RBR-" + RBR + "_settings-SlidingParaboloid_MedianFilterNoiseReduction-Yes_dark8";
processedPath = outP + "Signal refinement/" + label + "_processed.tif";
binaryPath = outP + "Signal refinement/" + label + "_binary.tif";
check("processed preview exists", File.exists(processedPath));
check("binary preview exists", File.exists(binaryPath));
compareToManual("processed preview equals manual steps", processedPath, inPreview + "dark8.tif", true, false, true, false, true, false);
check("Black background setting restored (was on)", blackBackgroundIsOn());

setOption("BlackBackground", false);
runTina("mode=preview input=[" + inPreview + "] output=[" + work + "out_preview2/] rbr=" + RBR);
check("Black background setting restored (was off)", !blackBackgroundIsOn());
setOption("BlackBackground", true);

if (File.exists(processedPath) && File.exists(binaryPath)) {
    open(processedPath);
    run("Duplicate...", "title=manualBinary");
    setOption("BlackBackground", false);
    run("Make Binary");
    setOption("BlackBackground", true);
    manualID = getImageID();
    open(binaryPath);
    binID = getImageID();
    check("binary preview equals manual Make Binary", imagesIdentical(binID, manualID));
    run("Close All");
}

// ---------------------------------------------------------------------------
// 6. Original file names are kept
// ---------------------------------------------------------------------------
section("6. Original file names kept");
inNames = work + "in_names/";
File.makeDirectory(inNames);
oddName = "GFAP Hippocampus_1 (STITCHED) [x]";
makeDark8(inNames + oddName + ".tif");
outN = work + "out_names/";
runTina("mode=standardise input=[" + inNames + "] output=[" + outN + "] group=TestN suffix=_standardised rbr=" + RBR + " sliding=true disable=false median=true");
check("output keeps original name plus suffix", File.exists(outN + oddName + "_standardised.tif"));
compareToManual("odd-name output equals manual steps", outN + oddName + "_standardised.tif", inNames + oddName + ".tif", true, false, true, false, true, false);
outNP = work + "out_names_preview/";
runTina("mode=preview input=[" + inNames + "] output=[" + outNP + "] rbr=" + RBR + " sliding=true disable=false median=true");
check("preview keeps original name", File.exists(outNP + "Signal refinement/RBR-" + RBR + "_settings-SlidingParaboloid_MedianFilterNoiseReduction-Yes_" + oddName + "_binary.tif"));

// ---------------------------------------------------------------------------
// Results
// ---------------------------------------------------------------------------
note("");
note("Passed: " + passes + ", failed: " + failures);
if (failures == 0 && passes > 0) {
    note("RESULT: PASS");
} else {
    note("RESULT: FAIL");
}
File.saveString(report, work + "test_results.txt");

// ============================================================================
// Helpers
// ============================================================================

function runTina(tinaArgs) {
    print("runTina: " + tinaArgs);
    run("Close All");
    runMacro(tinaPath, tinaArgs);
    // TINA switches batch mode off when it finishes; switch it back on so
    // test images stay registered without display windows.
    setBatchMode(true);
    run("Close All");
}

function note(text) {
    print(text);
    report = report + text + "\n";
}

function section(title) {
    note("");
    note("== " + title);
}

function check(name, ok) {
    if (ok) {
        passes = passes + 1;
        note("PASS  " + name);
    } else {
        failures = failures + 1;
        note("FAIL  " + name);
    }
}

// The macro language does not accept comparisons inside function
// arguments, so the helpers below compare with if statements.
function checkContains(name, text, expected) {
    ok = false;
    if (indexOf(text, expected) != -1) {
        ok = true;
    }
    check(name, ok);
}

function checkNotContains(name, text, unexpected) {
    ok = false;
    if (indexOf(text, unexpected) == -1) {
        ok = true;
    }
    check(name, ok);
}

function checkEq(name, actual, expected) {
    ok = false;
    if (actual == expected) {
        ok = true;
    } else {
        note("      expected " + expected + ", got " + actual);
    }
    check(name, ok);
}

function findLogs(dir, prefix) {
    found = newArray(0);
    if (!File.isDirectory(dir)) {
        return found;
    }
    files = getFileList(dir);
    for (i = 0; i < files.length; i++) {
        if (startsWith(files[i], prefix)) {
            found = Array.concat(found, files[i]);
        }
    }
    Array.sort(found);
    return found;
}

function setTestCalibration() {
    run("Properties...", "channels=1 slices=1 frames=1 pixel_width=0.65 pixel_height=0.65 voxel_depth=1 unit=micron");
}

function makeDark8(path) {
    newImage("dark8", "8-bit ramp", 200, 150, 1);
    run("Multiply...", "value=0.25");
    setColor(220);
    fillOval(40, 40, 30, 30);
    fillOval(120, 60, 18, 18);
    setColor(160);
    fillRect(150, 110, 25, 12);
    run("Select None");
    run("Add Specified Noise...", "standard=4");
    setTestCalibration();
    saveAs("Tiff", path);
    close();
}

function makeDark16(path) {
    newImage("dark16", "16-bit ramp", 200, 150, 1);
    run("Multiply...", "value=0.1");
    setColor(40000);
    fillOval(40, 40, 30, 30);
    fillOval(120, 60, 18, 18);
    run("Select None");
    run("Add Specified Noise...", "standard=300");
    resetMinAndMax();
    setTestCalibration();
    saveAs("Tiff", path);
    close();
}

function makeLight8(path) {
    makeDark8(path);
    open(path);
    run("Invert");
    saveAs("Tiff", path);
    close();
}

function makeRGB(path) {
    makeDark8(path);
    open(path);
    run("RGB Color");
    saveAs("Tiff", path);
    close();
}

function makeStack(path) {
    newImage("stack", "8-bit black", 60, 60, 3);
    saveAs("Tiff", path);
    close();
}

function manualPipeline(srcPath, to8bit, invertFirst, sliding, disable, median, invertAfter) {
    // The same steps a user would perform by hand in FIJI, written out
    // independently of TINA's own functions.
    open(srcPath);
    if (to8bit || bitDepth() == 24) {
        if (bitDepth() != 8) {
            run("8-bit");
        }
    }
    if (invertFirst) {
        run("Invert");
    }
    options = "rolling=" + RBR;
    if (sliding) {
        options = options + " sliding";
    }
    if (disable) {
        options = options + " disable";
    }
    run("Subtract Background...", options);
    if (median) {
        run("Median...", "radius=1");
    }
    if (invertAfter) {
        run("Invert");
    }
    return getImageID();
}

function compareToManual(name, tinaOutputPath, srcPath, to8bit, invertFirst, sliding, disable, median, invertAfter) {
    if (!File.exists(tinaOutputPath)) {
        check(name + " (output missing)", false);
        return;
    }
    refID = manualPipeline(srcPath, to8bit, invertFirst, sliding, disable, median, invertAfter);
    open(tinaOutputPath);
    outID = getImageID();
    check(name, imagesIdentical(outID, refID));
    run("Close All");
}

function imagesIdentical(idA, idB) {
    selectImage(idA);
    wA = getWidth();
    hA = getHeight();
    bA = bitDepth();
    selectImage(idB);
    if (getWidth() != wA || getHeight() != hA || bitDepth() != bA) {
        note("      size or bit depth differs: " + wA + "x" + hA + " " + bA + "-bit vs " + getWidth() + "x" + getHeight() + " " + bitDepth() + "-bit");
        return false;
    }
    imageCalculator("Difference create 32-bit", idA, idB);
    getRawStatistics(nPixels, mean, min, max);
    close();
    if (max != 0) {
        note("      maximum pixel difference: " + max);
        return false;
    }
    return true;
}

function checkCalibration(name, path) {
    open(path);
    getPixelSize(unit, pw, ph);
    close();
    ok = false;
    if (abs(pw - 0.65) < 1e-4 && abs(ph - 0.65) < 1e-4) {
        if (startsWith(unit, "micron") || unit == "um" || unit == "µm") {
            ok = true;
        }
    }
    if (!ok) {
        note("      calibration read back as: " + d2s(pw, 9) + " x " + d2s(ph, 9) + " " + unit);
    }
    check(name, ok);
}

function checkBitDepth(name, path, expected) {
    if (!File.exists(path)) {
        check(name + " (output missing)", false);
        return;
    }
    open(path);
    depth = bitDepth();
    close();
    checkEq(name, depth, expected);
}

function blackBackgroundIsOn() {
    // With Black background on, Make Binary produces a normal (non-inverting)
    // LUT; with it off, ImageJ uses an inverting LUT.
    newImage("bbtest", "8-bit black", 20, 20, 1);
    setColor(255);
    fillRect(5, 5, 10, 10);
    run("Select None");
    run("Make Binary");
    inverting = is("Inverting LUT");
    close();
    if (inverting) {
        return false;
    }
    return true;
}
