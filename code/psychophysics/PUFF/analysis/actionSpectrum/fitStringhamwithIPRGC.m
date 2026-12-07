% =========================================================================
% SCRIPT:     BADS Optimization & Photophobia Action Spectrum Comparison
% AUTHOR:     Sam Montoya (Aguirre Lab, University of Pennsylvania)
%
% SUMMARY:
%   Fits combined ipRGC and chromatic opponent photoreceptor weights to
%   Stringham photophobia action spectrum data using Bayesian Adaptive
%   Direct Search (BADS), then compares empirical and BADS-fitted models
%   against Stringham, Zele (converted from quantal to energy sensitivity),
%   and Fekete 2010 (10-degree offset) reference datasets.
%
% KEY OUTPUTS:
%   1. Console printout of BADS optimization progress and fitted weights.
%   2. 3x3 multi-panel figure comparing spectra, model weights, pathway
%      components, and sweeps across L-M, M-S, S-cone ipRGC, macular
%      pigment density, and lens density.
%   3. Standalone linear-normalized action spectrum comparison (peak = 1).
%   4. Standalone Zele quanta-to-energy conversion diagnostic plot
%      (peak-normalized log spectra before/after and wavelength shift).
%
% DEPENDENCIES:
%   - BADS optimization toolbox
%   - calculateActionSpectrum (supporting 'w_l_m', 'dmac_cone', 'dlens')
%   - MATLAB preferences ('combiExperiments'): 'projectBaseDir' and
%     'dropboxBaseDir'
%   - Reference CSVs: StringhamAvgPhotophobiaActionSpectrum.csv,
%     Zele2020PhotophobiaActionSpectrumDigitized.csv, and
%     Fekete2010DigitizedActionSpectrum10Degree.csv
% =========================================================================

%% 1. Path Resolution & Dependency Verification
% Require MATLAB preferences for projectBaseDir and dropboxBaseDir without fallbacks.
projectName = 'combiExperiments';

if ~ispref(projectName, 'projectBaseDir')
    error(['Preference ''projectBaseDir'' is not set for ''%s''.\n' ...
        'Set it in MATLAB using:\n' ...
        '  setpref(''%s'', ''projectBaseDir'', ''/path/to/combiExperiments'');'], ...
        projectName, projectName);
end
ProjectBaseDir = getpref(projectName, 'projectBaseDir');

if ~ispref(projectName, 'dropboxBaseDir')
    error(['Preference ''dropboxBaseDir'' is not set for ''%s''.\n' ...
        'Set it in MATLAB using:\n' ...
        '  setpref(''%s'', ''dropboxBaseDir'', ''/Users/samanthamontoya/Library/CloudStorage/Dropbox-Aguirre-BrainardLab/Sam Montoya'');'], ...
        projectName, projectName);
end
dropBoxBaseDir = getpref(projectName, 'dropboxBaseDir');

% Resolve Stringham dataset path from ProjectBaseDir.
filePath = fullfile(ProjectBaseDir, 'code', 'psychophysics', 'PUFF', 'analysis', ...
    'actionSpectrum', 'StringhamAvgPhotophobiaActionSpectrum.csv');

% Resolve Zele and Fekete (10-deg) dataset paths from dropBoxBaseDir.
rawDataDir = fullfile(dropBoxBaseDir, 'Montoya_2026_MelSquint', 'Figures', 'raw');
zelePath   = fullfile(rawDataDir, 'Zele2020PhotophobiaActionSpectrumDigitized.csv');
feketePath = fullfile(rawDataDir, 'Fekete2010DigitizedActionSpectrum10Degree.csv');

% Confirm that calculateActionSpectrum on the active path supports 'w_l_m'.
resolvedCalcPath = which('calculateActionSpectrum');
fprintf('Using calculateActionSpectrum from: %s\n', resolvedCalcPath);
if ~isempty(resolvedCalcPath) && exist(resolvedCalcPath, 'file')
    calcText = fileread(resolvedCalcPath);
    if ~contains(calcText, 'w_l_m')
        error(['The resolved calculateActionSpectrum at "%s" does not accept ''w_l_m''. ' ...
            'Save the updated calculateActionSpectrum.m earlier on your MATLAB path or convert this script to a function.'], ...
            resolvedCalcPath);
    end
end

%% 2. Load and Normalize Reference Datasets
% Stringham average log sensitivity across 440-640 nm (20 nm steps), peak-normalized to 0.
targetWl = (440:20:640)';
dataMatrix = readmatrix(filePath);
validY = dataMatrix(~isnan(dataMatrix(:, 2)), 2);
targetLogSens = validY(1:length(targetWl));
targetNorm = targetLogSens - max(targetLogSens);

% Zele data: retain quantal values for the conversion diagnostic plot, and
% convert to energy sensitivity using E = h*c/lambda (so S_energy ~ S_quanta / lambda).
if ~isempty(zelePath) && exist(zelePath, 'file')
    fprintf('Using Zele 2020 data from: %s\n', zelePath);
    zeleMatrix = readmatrix(zelePath);
    validZele = ~isnan(zeleMatrix(:, 1)) & ~isnan(zeleMatrix(:, 2));
    zeleWl = zeleMatrix(validZele, 1);
    zeleSensQuanta = max(zeleMatrix(validZele, 2), 1e-6);
    zeleLogSensQuanta = log10(zeleSensQuanta);
    zeleNormQuanta = zeleLogSensQuanta - max(zeleLogSensQuanta);

    % Convert quantal sensitivity to energy sensitivity and normalize peak to 0 in log10 units.
    zeleSens = zeleSensQuanta ./ zeleWl;
    zeleLogSens = log10(max(zeleSens, 1e-6));
    zeleNorm = zeleLogSens - max(zeleLogSens);
else
    warning('Zele data file could not be found at: %s. Skipping Zele plot.', zelePath);
    zeleWl = [];
    zeleSensQuanta = [];
    zeleNormQuanta = [];
    zeleSens = [];
    zeleNorm = [];
end

% Fekete 2010 (10-degree) data: round wavelengths to nearest nm and normalize peak to 0.
if ~isempty(feketePath) && exist(feketePath, 'file')
    fprintf('Using Fekete 2010 data from: %s\n', feketePath);
    feketeMatrix = readmatrix(feketePath);
    validRows = ~isnan(feketeMatrix(:, 1)) & ~isnan(feketeMatrix(:, 2));
    feketeWl = round(feketeMatrix(validRows, 1));
    feketeSens = feketeMatrix(validRows, 2);
    feketeLogSens = log10(max(feketeSens, 1e-6));
    feketeNorm = feketeLogSens - max(feketeLogSens);
else
    warning('Fekete 2010 data file could not be found at: %s. Skipping Fekete plot.', feketePath);
    feketeWl = [];
    feketeNorm = [];
end

%% 3. BADS Optimization of Photoreceptor Weights
% Reset BADS subfolders before adding badsRoot to avoid shadowed or stale paths.
badsRoot = '/Users/samanthamontoya/Documents/MATLAB/toolboxes/bads';
pathCell = strsplit(path, pathsep);
badsSubpaths = pathCell(contains(pathCell, badsRoot));
if ~isempty(badsSubpaths)
    rmpath(strjoin(badsSubpaths, pathsep));
end
addpath(badsRoot);

% Optimization vector: [w_mel, w_lm_iprgc, w_s_iprgc, w_l_m_opponent]
w0  = [1.0, 0.2, -0.1, 0.0];
lb  = [-inf, -inf, -inf, 0];
ub  = [inf, inf, inf, inf];
plb = [0.0, -2.0, -2.0, 0];
pub = [2.0,  2.0,  2.0,  2.0];

fprintf('Fitting combined ipRGC + (L-M) weights to Stringham data via BADS...\n');
rng(0); % Fix random seed for reproducible BADS optimization runs
bestW2 = bads(@(w) stringhamObjective(w, targetWl, targetLogSens, 2), ...
    w0, lb, ub, plb, pub);
fprintf('Optimal Weights: Mel = %.2f, ipRGC L+M = %.2f, ipRGC S = %.2f, Opponent L-M = %.2f\n', ...
    bestW2(1), bestW2(2), bestW2(3), bestW2(4));

%% 4. Generate Empirical and BADS-Fitted Action Spectra
% Empirical weights: [w_mel, w_lm, w_s, w_l_m, w_m_s] evaluated at 10-deg field size.
w_emp = [1.0, 0.2, -0.1, 0.0, 0.0];
plotWl = (380:1:700)';
[~, senseEmp] = calculateActionSpectrum(ones(size(plotWl)), plotWl, ...
    'fieldSize', 10, 'w_mel', w_emp(1), 'w_lm', w_emp(2), 'w_s', w_emp(3), ...
    'w_l_m', w_emp(4), 'w_m_s', w_emp(5));
[~, senseFit] = calculateActionSpectrum(ones(size(plotWl)), plotWl, ...
    'fieldSize', 2, 'w_mel', bestW2(1), 'w_lm', bestW2(2), 'w_s', bestW2(3), ...
    'w_l_m', bestW2(4), 'w_m_s', 0.0);

% Peak-normalize log10 model spectra for visual comparison against empirical datasets.
logEmpNorm = log10(max(senseEmp.combinedActionSpectrum(:), 1e-6));
logEmpNorm = logEmpNorm - max(logEmpNorm);
logFitNorm = log10(max(senseFit.combinedActionSpectrum(:), 1e-6));
logFitNorm = logFitNorm - max(logFitNorm);

%% 5. Multi-Panel Overview Figure (3x3 Layout)
fig = figure('Color', 'w', 'Position', [-799, 929, 1365, 999]);

feketeColor   = [0.50, 0.50, 0.50];
feketeEdge    = [0.25, 0.25, 0.25];
refMarkerSize = 5;

% --- Subplot 1: Action Spectrum Comparison (Log Scale) ---
ax1 = subplot(3, 3, 1);
hold on; grid off;
hStr1 = plot(targetWl, targetNorm, 'ko', 'MarkerFaceColor', 'k', 'MarkerSize', 6, ...
    'DisplayName', sprintf('Stringham (foveal, size = 5.75%s)', char(176)));
hAll1 = hStr1;
if ~isempty(zeleWl)
    hZel1 = plot(zeleWl, zeleNorm, 'kd', 'MarkerFaceColor', 'none', 'LineWidth', 1.5, 'MarkerSize', 6.5, ...
        'DisplayName', 'Zele (full field, energy)');
    hAll1 = [hAll1, hZel1]; %#ok<AGROW>
end
if ~isempty(feketeWl)
    hFek1 = plot(feketeWl, feketeNorm, 's', 'Color', feketeEdge, 'MarkerFaceColor', feketeColor, ...
        'LineWidth', 1.0, 'MarkerSize', 6, ...
        'DisplayName', sprintf('Fekete 2010 (10%s, size = 2%s)', char(176)));
    hAll1 = [hAll1, hFek1]; %#ok<AGROW>
end
plot(plotWl, logEmpNorm, '-', 'Color', [0.00, 0.50, 0.50], 'LineWidth', 2, ...
    'DisplayName', sprintf('Empirical (10%s)', char(176)));
plot(plotWl, logFitNorm, '--', 'Color', [0.00, 0.25, 0.50], 'LineWidth', 2.5, ...
    'DisplayName', 'BADS Fit');
uistack(hAll1, 'top');
xlabel('Wavelength (nm)'); ylabel('Log_{10} Relative Sensitivity');
title('Action Spectrum Comparison');
xlim([380 650]); ylim([-1.2 0.1]); yticks(-1.2:0.2:0.2);
set(ax1, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10, 'ActivePositionProperty', 'position');
legend('Location', 'eastoutside', 'Box', 'off');

% --- Subplot 2: Summary Card of Empirical vs. BADS Weights ---
ax2 = subplot(3, 3, 2);
axis off;
weightSummaryStr = sprintf([ ...
    '\\bfEmpirical Model Weights (10\\circ):\\rm\n' ...
    '  \\bullet w_{mel} (Melanopsin) = %.2f\n' ...
    '  \\bullet w_{lm}  (ipRGC L+M)  = %.2f\n' ...
    '  \\bullet w_s   (ipRGC -S)   = %.2f\n' ...
    '  \\bullet w_{l-m} (Opponent)   = %.2f\n' ...
    '  \\bullet w_{m-s} (Opponent)   = %.2f\n\n' ...
    '\\bfBest BADS Fit Weights:\\rm\n' ...
    '  \\bullet w_{mel} (Melanopsin) = %.2f\n' ...
    '  \\bullet w_{lm}  (ipRGC L+M)  = %.2f\n' ...
    '  \\bullet w_s   (ipRGC -S)   = %.2f\n' ...
    '  \\bullet w_{l-m} (Opponent)   = %.2f'], ...
    w_emp(1), w_emp(2), w_emp(3), w_emp(4), w_emp(5), ...
    bestW2(1), bestW2(2), bestW2(3), bestW2(4));
text(0.1, 0.5, weightSummaryStr, ...
    'Units', 'normalized', ...
    'FontSize', 9.5, ...
    'FontName', 'Helvetica', ...
    'VerticalAlignment', 'middle', ...
    'BackgroundColor', [0.96 0.96 0.96], ...
    'EdgeColor', [0.7 0.7 0.7], ...
    'Margin', 10);

% --- Subplot 3: Normalized Individual Photoreceptor & Opponent Channels ---
ax3 = subplot(3, 3, 3);
hold on; grid off;
melNorm     = senseFit.Mel(:) ./ max(senseFit.Mel(:));
lNorm       = senseFit.L(:) ./ max(senseFit.L(:));
mNorm       = senseFit.M(:) ./ max(senseFit.M(:));
sNorm       = senseFit.S(:) ./ max(senseFit.S(:));
lmNorm      = senseFit.LM_combined(:) ./ max(senseFit.LM_combined(:));
lMinusMNorm = senseFit.LM_opponent(:) ./ max(senseFit.LM_opponent(:));
mMinusSNorm = senseFit.MS_opponent(:) ./ max(senseFit.MS_opponent(:));
plot(plotWl, melNorm, '-', 'Color', [0.00, 0.80, 0.80], 'LineWidth', 2, 'DisplayName', 'Melanopsin');
plot(plotWl, lNorm, '-', 'Color', [0.85, 0.10, 0.10], 'LineWidth', 2, 'DisplayName', 'L Cone');
plot(plotWl, mNorm, '-', 'Color', [0.10, 0.70, 0.20], 'LineWidth', 2, 'DisplayName', 'M Cone');
plot(plotWl, sNorm, '-', 'Color', [0.00, 0.45, 0.85], 'LineWidth', 2, 'DisplayName', 'S Cone');
plot(plotWl, lmNorm, '-', 'Color', [0.90, 0.70, 0.00], 'LineWidth', 2, 'DisplayName', 'L+M Cone');
plot(plotWl, lMinusMNorm, '-', 'Color', [0.60, 0.30, 0.10], 'LineWidth', 2, 'DisplayName', 'L-M Chromatic');
plot(plotWl, mMinusSNorm, '-', 'Color', [0.50, 0.20, 0.60], 'LineWidth', 2, 'DisplayName', 'M-S Chromatic');
yline(0, 'k:', 'HandleVisibility', 'off');
xlabel('Wavelength (nm)'); ylabel('Normalized Sensitivity');
title('Normalized Pathway Components');
xlim([380 650]); ylim([-1.0 1.1]); yticks(-1.0:0.5:1.0);
set(ax3, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10, 'ActivePositionProperty', 'position');
legend('Location', 'eastoutside', 'Box', 'off');

% --- Subplot 4: Sweep of L-M Opponent Weight over Empirical Base ---
ax4 = subplot(3, 3, 4);
hold on; grid off;
w_lm_vals = [0.0, 0.1, 0.25, 0.5, 0.75, 1.0];
sweepColorsLM = copper(length(w_lm_vals));
for i = 1:length(w_lm_vals)
    w_lm_curr = w_lm_vals(i);
    [~, senseSweep] = calculateActionSpectrum(ones(size(plotWl)), plotWl, ...
        'fieldSize', 2, 'w_mel', w_emp(1), 'w_lm', w_emp(2), 'w_s', w_emp(3), 'w_l_m', w_lm_curr);
    logSweep = log10(max(senseSweep.combinedActionSpectrum(:), 1e-6));
    logSweep = logSweep - max(logSweep);
    plot(plotWl, logSweep, 'LineWidth', 1.8, 'Color', sweepColorsLM(i,:), ...
        'DisplayName', sprintf('w_{L-M} = %.2f', w_lm_curr));
end
plot(targetWl, targetNorm, 'ko', 'MarkerFaceColor', 'k', 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off');
if ~isempty(zeleWl), plot(zeleWl, zeleNorm, 'kd', 'MarkerFaceColor', 'none', 'LineWidth', 1.2, 'MarkerSize', refMarkerSize + 0.5, 'HandleVisibility', 'off'); end
if ~isempty(feketeWl), plot(feketeWl, feketeNorm, 's', 'Color', feketeEdge, 'MarkerFaceColor', feketeColor, 'LineWidth', 0.8, 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off'); end
xlabel('Wavelength (nm)'); ylabel('Log_{10} Relative Sensitivity');
title('Effect of Moderate L-M Addition');
xlim([380 650]); ylim([-1.2 0.1]); yticks(-1.2:0.2:0.2);
set(ax4, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10, 'ActivePositionProperty', 'position');
legend('Location', 'eastoutside', 'Box', 'off');

% --- Subplot 5: Sweep of M-S Opponent Weight over Empirical Base ---
ax5 = subplot(3, 3, 5);
hold on; grid off;
w_ms_vals = [0.0, 0.1, 0.25, 0.5, 0.75, 1.0];
sweepColorsMS = winter(length(w_ms_vals));
for i = 1:length(w_ms_vals)
    w_ms_curr = w_ms_vals(i);
    [~, senseSweep] = calculateActionSpectrum(ones(size(plotWl)), plotWl, ...
        'fieldSize', 2, 'w_mel', w_emp(1), 'w_lm', w_emp(2), 'w_s', w_emp(3), 'w_m_s', w_ms_curr);
    logSweep = log10(max(senseSweep.combinedActionSpectrum(:), 1e-6));
    logSweep = logSweep - max(logSweep);
    plot(plotWl, logSweep, 'LineWidth', 1.8, 'Color', sweepColorsMS(i,:), ...
        'DisplayName', sprintf('w_{M-S} = %.2f', w_ms_curr));
end
plot(targetWl, targetNorm, 'ko', 'MarkerFaceColor', 'k', 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off');
if ~isempty(zeleWl), plot(zeleWl, zeleNorm, 'kd', 'MarkerFaceColor', 'none', 'LineWidth', 1.2, 'MarkerSize', refMarkerSize + 0.5, 'HandleVisibility', 'off'); end
if ~isempty(feketeWl), plot(feketeWl, feketeNorm, 's', 'Color', feketeEdge, 'MarkerFaceColor', feketeColor, 'LineWidth', 0.8, 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off'); end
xlabel('Wavelength (nm)'); ylabel('Log_{10} Relative Sensitivity');
title('Effect of Moderate M-S Addition');
xlim([380 650]); ylim([-1.2 0.1]); yticks(-1.2:0.2:0.2);
set(ax5, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10, 'ActivePositionProperty', 'position');
legend('Location', 'eastoutside', 'Box', 'off');

% --- Subplot 6: Sweep of Negative S-Cone Weight in ipRGC Combination ---
ax6 = subplot(3, 3, 6);
hold on; grid off;
w_s_sweep = [0.0, -0.05, -0.10, -0.20, -0.40];
iprgcColors = summer(length(w_s_sweep));
for i = 1:length(w_s_sweep)
    ws_curr = w_s_sweep(i);
    [~, senseSweep] = calculateActionSpectrum(ones(size(plotWl)), plotWl, ...
        'fieldSize', 2, 'w_mel', 1.0, 'w_lm', 0.2, 'w_s', ws_curr, 'w_l_m', 0.0, 'w_m_s', 0.0);
    logSweep = log10(max(senseSweep.combinedActionSpectrum(:), 1e-6));
    logSweep = logSweep - max(logSweep);
    plot(plotWl, logSweep, 'LineWidth', 1.8, 'Color', iprgcColors(i,:), ...
        'DisplayName', sprintf('w_S = %.2f', ws_curr));
end
plot(targetWl, targetNorm, 'ko', 'MarkerFaceColor', 'k', 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off');
if ~isempty(zeleWl), plot(zeleWl, zeleNorm, 'kd', 'MarkerFaceColor', 'none', 'LineWidth', 1.2, 'MarkerSize', refMarkerSize + 0.5, 'HandleVisibility', 'off'); end
if ~isempty(feketeWl), plot(feketeWl, feketeNorm, 's', 'Color', feketeEdge, 'MarkerFaceColor', feketeColor, 'LineWidth', 0.8, 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off'); end
xlabel('Wavelength (nm)'); ylabel('Log_{10} Relative Sensitivity');
title('ipRGC Pathway: (L+M) - S Sweep');
xlim([380 650]); ylim([-1.2 0.1]); yticks(-1.2:0.2:0.2);
set(ax6, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10, 'ActivePositionProperty', 'position');
legend('Location', 'eastoutside', 'Box', 'off');

% --- Subplot 7: Cone-Only Macular Pigment Optical Density Sweep ---
ax7 = subplot(3, 3, 7);
hold on; grid off;
dmac_vals = [-100, -50, 0, 50, 100];
mpodColors = parula(length(dmac_vals));
for i = 1:length(dmac_vals)
    dmac_curr = dmac_vals(i);
    [~, senseMPSweep] = calculateActionSpectrum(ones(size(plotWl)), plotWl, ...
        'fieldSize', 2, 'w_mel', w_emp(1), 'w_lm', w_emp(2), 'w_s', w_emp(3), ...
        'dmac_cone', dmac_curr);
    logMPSweep = log10(max(senseMPSweep.combinedActionSpectrum(:), 1e-6));
    logMPSweep = logMPSweep - max(logMPSweep);
    plot(plotWl, logMPSweep, 'LineWidth', 1.8, 'Color', mpodColors(i,:), ...
        'DisplayName', sprintf('\\Delta Macular = %+d%%', dmac_curr));
end
plot(targetWl, targetNorm, 'ko', 'MarkerFaceColor', 'k', 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off');
if ~isempty(zeleWl), plot(zeleWl, zeleNorm, 'kd', 'MarkerFaceColor', 'none', 'LineWidth', 1.2, 'MarkerSize', refMarkerSize + 0.5, 'HandleVisibility', 'off'); end
if ~isempty(feketeWl), plot(feketeWl, feketeNorm, 's', 'Color', feketeEdge, 'MarkerFaceColor', feketeColor, 'LineWidth', 0.8, 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off'); end
xlabel('Wavelength (nm)'); ylabel('Log_{10} Relative Sensitivity');
title('Cone-Only Macular Density Sweep');
xlim([380 650]); ylim([-1.2 0.1]); yticks(-1.2:0.2:0.2);
set(ax7, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10, 'ActivePositionProperty', 'position');
legend('Location', 'eastoutside', 'Box', 'off');

% --- Subplot 8: Combined Lens Density Sweep (Cones + Melanopsin) ---
ax8 = subplot(3, 3, 8);
hold on; grid off;
dlens_vals = [-100, -50, 0, 50, 100];
lensColors = autumn(length(dlens_vals));
for i = 1:length(dlens_vals)
    dlens_curr = dlens_vals(i);
    [~, senseLensSweep] = calculateActionSpectrum(ones(size(plotWl)), plotWl, ...
        'fieldSize', 2, 'w_mel', w_emp(1), 'w_lm', w_emp(2), 'w_s', w_emp(3), ...
        'dlens', dlens_curr);
    logLensSweep = log10(max(senseLensSweep.combinedActionSpectrum(:), 1e-6));
    logLensSweep = logLensSweep - max(logLensSweep);
    plot(plotWl, logLensSweep, 'LineWidth', 1.8, 'Color', lensColors(i,:), ...
        'DisplayName', sprintf('\\Delta Lens = %+d%%', dlens_curr));
end
plot(targetWl, targetNorm, 'ko', 'MarkerFaceColor', 'k', 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off');
if ~isempty(zeleWl), plot(zeleWl, zeleNorm, 'kd', 'MarkerFaceColor', 'none', 'LineWidth', 1.2, 'MarkerSize', refMarkerSize + 0.5, 'HandleVisibility', 'off'); end
if ~isempty(feketeWl), plot(feketeWl, feketeNorm, 's', 'Color', feketeEdge, 'MarkerFaceColor', feketeColor, 'LineWidth', 0.8, 'MarkerSize', refMarkerSize, 'HandleVisibility', 'off'); end
xlabel('Wavelength (nm)'); ylabel('Log_{10} Relative Sensitivity');
title('Total Lens Density Sweep');
xlim([380 650]); ylim([-1.2 0.1]); yticks(-1.2:0.2:0.2);
set(ax8, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10, 'ActivePositionProperty', 'position');
legend('Location', 'eastoutside', 'Box', 'off');

% --- Subplot 9: Reserved Blank Tile ---
ax9 = subplot(3, 3, 9);
axis off;

% Enforce uniform axes width so side legends do not shrink plot boxes unevenly.
allAxes = [ax1, ax3, ax4, ax5, ax6, ax7, ax8];
for i = 1:length(allAxes)
    pos = get(allAxes(i), 'Position');
    pos(3) = 0.18;
    set(allAxes(i), 'Position', pos);
end

%% 6. Standalone Linear-Normalized Action Spectrum Comparison (Peak = 1)
figLinear = figure('Color', 'w', 'Position', [120 120 750 520]);
axLinear = axes(figLinear);
hold(axLinear, 'on');
grid(axLinear, 'off');

targetLinNorm = 10 .^ targetLogSens;
targetLinNorm = targetLinNorm ./ max(targetLinNorm);
hStrLin = plot(axLinear, targetWl, targetLinNorm, 'ko', ...
    'MarkerFaceColor', 'k', 'MarkerSize', 6, ...
    'DisplayName', sprintf('Stringham (foveal, size = 5.75%s)', char(176)));
hAllLin = hStrLin;

if ~isempty(zeleWl) && exist('zeleSens', 'var') && ~isempty(zeleSens)
    zeleLinNorm = zeleSens(:) ./ max(zeleSens(:));
    hZelLin = plot(axLinear, zeleWl, zeleLinNorm, 'kd', ...
        'MarkerFaceColor', 'none', 'LineWidth', 1.5, 'MarkerSize', 6.5, ...
        'DisplayName', 'Zele (full field, energy)');
    hAllLin = [hAllLin, hZelLin]; %#ok<AGROW>
end

if ~isempty(feketeWl) && exist('feketeSens', 'var') && ~isempty(feketeSens)
    feketeLinNorm = feketeSens(:) ./ max(feketeSens(:));
    hFekLin = plot(axLinear, feketeWl, feketeLinNorm, 's', ...
        'Color', feketeEdge, 'MarkerFaceColor', feketeColor, ...
        'LineWidth', 1.0, 'MarkerSize', 6, ...
        'DisplayName', sprintf('Fekete 2010 (10%s, size = 2%s)', char(176)));
    hAllLin = [hAllLin, hFekLin]; %#ok<AGROW>
end

empLinRaw = senseEmp.combinedActionSpectrum(:);
empLinNorm = empLinRaw ./ max(empLinRaw);
plot(axLinear, plotWl, empLinNorm, '-', ...
    'Color', [0.00, 0.50, 0.50], 'LineWidth', 2, ...
    'DisplayName', sprintf('Empirical (10%s)', char(176)));

fitLinRaw = senseFit.combinedActionSpectrum(:);
fitLinNorm = fitLinRaw ./ max(fitLinRaw);
plot(axLinear, plotWl, fitLinNorm, '--', ...
    'Color', [0.00, 0.25, 0.50], 'LineWidth', 2.5, ...
    'DisplayName', 'BADS Fit');

uistack(hAllLin, 'top');
xlabel(axLinear, 'Wavelength (nm)');
ylabel(axLinear, 'Normalized Relative Sensitivity');
title(axLinear, 'Action Spectrum Comparison (Linear)');
xlim(axLinear, [380 650]);
ylim(axLinear, [0 1.1]);
yticks(axLinear, 0:0.2:1.0);
set(axLinear, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10);
legend(axLinear, 'Location', 'eastoutside', 'Box', 'off');

%% 7. Standalone Zele Conversion Plot (Quanta vs. Energy Units)
if ~isempty(zeleWl) && ~isempty(zeleNormQuanta) && ~isempty(zeleNorm)
    figZeleConv = figure('Color', 'w', 'Position', [180 180 1050 440]);

    % Left panel: Peak-normalized log10 sensitivity before and after conversion.
    axZ1 = subplot(1, 2, 1);
    hold(axZ1, 'on'); grid(axZ1, 'off');
    plot(axZ1, zeleWl, zeleNormQuanta, '-o', ...
        'Color', [0.25, 0.25, 0.25], 'MarkerFaceColor', [0.75, 0.75, 0.75], ...
        'LineWidth', 1.8, 'MarkerSize', 6, ...
        'DisplayName', 'Before: Quanta (S_{quanta})');
    plot(axZ1, zeleWl, zeleNorm, '-d', ...
        'Color', [0.00, 0.45, 0.75], 'MarkerFaceColor', 'none', ...
        'LineWidth', 1.8, 'MarkerSize', 6.5, ...
        'DisplayName', 'After: Energy (S_{quanta} / \lambda)');
    xlabel(axZ1, 'Wavelength (nm)');
    ylabel(axZ1, 'Peak-Normalized Log_{10} Sensitivity');
    title(axZ1, 'Zele Peak-Normalized Log Sensitivity');
    xlim(axZ1, [min(zeleWl)-10, max(zeleWl)+10]);
    set(axZ1, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10);
    legend(axZ1, 'Location', 'best', 'Box', 'off');

    % Right panel: Wavelength-dependent difference between normalized energy and quantal curves.
    axZ2 = subplot(1, 2, 2);
    hold(axZ2, 'on'); grid(axZ2, 'off');
    logDiffNorm = zeleNorm - zeleNormQuanta;
    plot(axZ2, zeleWl, logDiffNorm, '-s', ...
        'Color', [0.00, 0.50, 0.50], 'MarkerFaceColor', [0.00, 0.50, 0.50], ...
        'LineWidth', 1.8, 'MarkerSize', 5.5);
    yline(axZ2, 0, 'k:', 'HandleVisibility', 'off');
    xlabel(axZ2, 'Wavelength (nm)');
    ylabel(axZ2, '\Delta Log_{10} Relative Sensitivity (Energy - Quanta)');
    title(axZ2, 'Wavelength-Dependent Shift (1/\lambda Factor)');
    xlim(axZ2, [min(zeleWl)-10, max(zeleWl)+10]);
    set(axZ2, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10);
end

%% 8. Support Functions
% Objective function for BADS: computes RMSE in log10 space between Stringham
% target sensitivities and the model after fitting a vertical offset.
function rmse = stringhamObjective(w, targetWl, targetLogSens, fieldSize)
[~, sense] = calculateActionSpectrum(ones(size(targetWl)), targetWl, ...
    'fieldSize', fieldSize, 'w_mel', w(1), 'w_lm', w(2), 'w_s', w(3), 'w_l_m', w(4));
modelVals = sense.combinedActionSpectrum(:);
targetVals = targetLogSens(:);
modelLog = log10(max(modelVals, 1e-6));
offset = mean(targetVals - modelLog);
modelLog = modelLog + offset;
rmse = sqrt(mean((targetVals - modelLog).^2));
end

% Computes CIE cone and melanopsin fundamentals, converts from quantal to
% energy units, applies optional lens/macular density shifts, and combines
% ipRGC and chromatic opponent weights into a total action spectrum.
function [squintSignal, sense] = calculateActionSpectrum(watts, lambda, options)
arguments
    watts (1,:) double
    lambda (1,:) double
    options.age (1,1) double = 25
    options.fieldSize (1,1) double = 10
    options.pupilSize (1,1) double = 3
    options.w_mel (1,1) double = 1.0
    options.w_lm (1,1) double = 0.2
    options.w_s (1,1) double = -0.1
    options.w_l_m (1,1) double = 0.0
    options.w_m_s (1,1) double = 0.0
    options.dmac_cone (1,1) double = 0
    options.dlens (1,1) double = 0
end
lambdaRow = lambda(:)';
S = [lambdaRow(1) (lambdaRow(2)-lambdaRow(1)) length(lambdaRow)];

% Compute CIE cone fundamentals with optional individual difference adjustments.
if options.dmac_cone ~= 0 || options.dlens ~= 0
    indDiffParamsCone = struct(...
        'dlens', options.dlens, ...
        'dmac', options.dmac_cone, ...
        'dcone', [0; 0; 0], ...
        'dphotopigment', [0; 0; 0], ...
        'lambdaMaxShift', [0; 0; 0], ...
        'shiftType', 'linear' ...
    );
    [T_lms_quantal_norm] = ComputeCIEConeFundamentals( ...
        S, options.fieldSize, options.age, options.pupilSize, ...
        [], [], [], [], [], [], indDiffParamsCone);
else
    [T_lms_quantal_norm] = ComputeCIEConeFundamentals( ...
        S, options.fieldSize, options.age, options.pupilSize);
end

% Compute melanopsin fundamental and convert both melanopsin and cone
% fundamentals from quantal to energy representation.
[T_mel_quantal_norm] = ComputeCIEMelFundamental( ...
    S, options.fieldSize, max(20, options.age), options.pupilSize, []);
T_mel_energy = EnergyToQuanta(S, T_mel_quantal_norm')';
T_lms_energy = EnergyToQuanta(S, T_lms_quantal_norm')';

% Apply optional lens transmittance scaling across all channels.
if options.dlens ~= 0
    [~, dLensMag] = LensTransmittance(S, 'Human', 'CIE', max(20, options.age));
    lensScaleFactor = 10 .^ (-dLensMag(:)' .* (options.dlens / 100));
    T_mel_energy = T_mel_energy .* lensScaleFactor;
end

% Normalize individual channels to their peak values.
sense.Mel = T_mel_energy(1,:) ./ max(T_mel_energy(1,:));
sense.L   = T_lms_energy(1,:) ./ max(T_lms_energy(1,:));
sense.M   = T_lms_energy(2,:) ./ max(T_lms_energy(2,:));
sense.S   = T_lms_energy(3,:) ./ max(T_lms_energy(3,:));
tempLM_ret = T_lms_energy(1,:) + T_lms_energy(2,:);
sense.LM_combined = tempLM_ret ./ max(tempLM_ret);

% Combine weighted melanopsin and cone inputs into ipRGC and full action spectra.
sense.iprgcActionSpectrum = (options.w_mel * sense.Mel) + ...
    (options.w_lm  * sense.LM_combined) + ...
    (options.w_s   * sense.S);

sense.LM_opponent = sense.L - sense.M;
sense.MS_opponent = sense.M - sense.S;
sense.combinedActionSpectrum = sense.iprgcActionSpectrum + ...
    (options.w_l_m * sense.LM_opponent) + ...
    (options.w_m_s * sense.MS_opponent);

% Integrate combined action spectrum weighted by stimulus power (watts).
totalNeuralDrive = sum(sense.combinedActionSpectrum .* watts);
squintSignal = log10(max(totalNeuralDrive, 1e-4));
end