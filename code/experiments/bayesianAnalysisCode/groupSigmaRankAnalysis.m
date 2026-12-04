% =========================================================================
% STATISTICAL METHODOLOGY
% =========================================================================
% To evaluate the hypothesis that the sigmaRef and / or sigmaTest parameter
% monotonically increases across a specific sequence of stimulus conditions
% (low light/low contrast, low light/high contrast, high light/low
% contrast, and high light/high contrast) to a different degree in the
% migraine group as compared to the control group, a two-stage
% non-parametric rank-order analysis was employed. First, sigma values
% were collapsed across the stimulus frequency dimension by taking the
% mean. Next, to quantify adherence to the hypothesized monotonic growth, a
% within-subject trend score was calculated for each participant. This was
% achieved by computing the Spearman's rank correlation coefficient (rho)
% between the individual's frequency-averaged sigma values and the
% hypothesized ordinal condition vector [1, 2, 3, 4]. Finally, to determine
% if this monotonic scaling effect was significantly different in the
% migraine cohort, the resulting subject-level Spearman's rho values were
% compared between the migraine and control groups using a two-tailed
% Mann-Whitney U test (Wilcoxon rank-sum test). Analysis was performed in
% MATLAB.
%
% =========================================================================
% RESULTS DESCRIPTION
% =========================================================================
% To evaluate how perceptual performance scaled across the ascending
% sequence of stimulus conditions (low light/low contrast to high
% light/high contrast), we quantified within-subject monotonic trends using
% Spearman's rank correlation (rho). Because smaller sigma values reflect
% better perceptual performance, a positive rho indicates worsening
% performance across the stimulus sequence, while a negative rho indicates
% improving performance. Notably, visual inspection of the between-group
% differences in mean sigma values reveals that under the baseline low
% light, low contrast (LL/LC) condition, the migraine group produced a
% negative difference score relative to controls for both parameters. This
% indicates smaller mean sigma values, and therefore better baseline
% perceptual performance, in the migraine cohort.
% 
% For the sigmaRef parameter, the control group exhibited no systematic
% change across the stimulus order (median rho = 0.000). In contrast, the
% migraine cohort demonstrated a positive monotonic trend (median rho =
% 0.600), indicating that their sigmaRef values increased, reflecting a
% systematic worsening of perceptual performance, as the stimulus conditions
% intensified. This difference in rank-order scaling between the two groups
% was statistically significant (Mann-Whitney U, p = 0.0367). Consequently,
% the difference plot illustrates the migraine group transitioning from an
% initial perceptual advantage at baseline (LL/LC) to a performance deficit
% relative to controls under higher-intensity conditions.
% 
% A distinct pattern emerged for the sigmaTest parameter. The control group
% displayed a strong negative trend (median rho = -0.800), meaning their
% sigmaTest values reliably decreased, which reflects robustly improving
% performance across the stimulus sequence. The migraine group, however,
% exhibited a significantly blunted trajectory (median rho = -0.200). The
% group comparison revealed that the migraine cohort demonstrated
% significantly less performance improvement than the healthy controls as
% the stimulus conditions intensified (p = 0.0043). While the migraine
% group again started with better perceptual performance at the LL/LC
% baseline, this advantage was rapidly lost as stimulus intensity
% increased; the mean difference between groups crossed zero and became
% positive at higher intensities, indicating that controls ultimately
% outperformed the migraine cohort at higher stimulus intensities.
% =========================================================================
dropBoxBaseDir = getpref('combiExperiments','dropboxBaseDir');
dropBoxSubDir = 'FLIC_analysis';
projectName = 'dichopticFlicker';
experimentName = 'sigmaData';
dataDir = fullfile(dropBoxBaseDir, dropBoxSubDir, projectName, experimentName);

migraineFilePath = fullfile(dataDir, '15Migrainer_individualSigmaFits.mat');
controlFilePath  = fullfile(dataDir, '15Control_individualSigmaFits.mat');
variableName = {'sigmaRefMatrix','sigmaTestMatrix'};

% Ordered labels for plotting mapped to [LL/LC, LL/HC, HL/LC, HL/HC]
orderedLabels = {'LL/LC', 'LL/HC', 'HL/LC', 'HL/HC'}; 

% -------------------------------------------------------------------------
% STEP 1: LOAD AND ORGANIZE DATA ACROSS PARAMETERS
% -------------------------------------------------------------------------
paramData = cell(1, length(variableName));
allVals   = [];

for ii = 1:length(variableName)
    % 1. Load data and average across the 5 frequency dimensions
    % Data dimensions: [subject, contrast, light level, frequency]
    ctrlData = load(controlFilePath, variableName{ii});
    migrData = load(migraineFilePath, variableName{ii});
    
    ctrl_avg = mean(ctrlData.(variableName{ii}), 4);
    migr_avg = mean(migrData.(variableName{ii}), 4);
    
    % Extract conditions matching the literal sequence: LL/LC, LL/HC, HL/LC, HL/HC
    % Seq 1: LL/LC -> contrast 1, light 1
    % Seq 2: LL/HC -> contrast 2, light 1
    % Seq 3: HL/LC -> contrast 1, light 2
    % Seq 4: HL/HC -> contrast 2, light 2
    ctrl_ordered = [ctrl_avg(:,1,1), ctrl_avg(:,2,1), ctrl_avg(:,1,2), ctrl_avg(:,2,2)];
    migr_ordered = [migr_avg(:,1,1), migr_avg(:,2,1), migr_avg(:,1,2), migr_avg(:,2,2)];
    
    paramData{ii}.ctrl_avg     = ctrl_avg;
    paramData{ii}.migr_avg     = migr_avg;
    paramData{ii}.ctrl_ordered = ctrl_ordered;
    paramData{ii}.migr_ordered = migr_ordered;
    
    allVals = [allVals; ctrl_ordered(:); migr_ordered(:)]; %#ok<AGROW>
end

yMinShared = min(0, floor(min(allVals) * 10) / 10);
yMaxShared = ceil(max(allVals) * 10) / 10;

% -------------------------------------------------------------------------
% FIGURE 1: SUBJECT TRAJECTORIES ACROSS ORDERED CONDITIONS
% -------------------------------------------------------------------------
figTraj = figure('Position', [100, 100, 900, 420], 'Name', 'Condition Trajectories', 'Color', 'w');

for ii = 1:length(variableName)
    ctrl_ordered = paramData{ii}.ctrl_ordered;
    migr_ordered = paramData{ii}.migr_ordered;
    
    figure(figTraj);
    subplot(1, 2, ii);
    hold on;
    
    % Faint individual subject lines
    plot(1:4, ctrl_ordered', '-', 'Color', [0.4 0.4 0.4 0.25], 'LineWidth', 1);
    plot(1:4, migr_ordered', '-', 'Color', [0.8 0.2 0.2 0.25], 'LineWidth', 1);
    
    % Group means +/- SEM
    muC  = mean(ctrl_ordered, 1);
    semC = std(ctrl_ordered, 0, 1) ./ sqrt(size(ctrl_ordered, 1));
    muM  = mean(migr_ordered, 1);
    semM = std(migr_ordered, 0, 1) ./ sqrt(size(migr_ordered, 1));
    
    hC = errorbar(1:4, muC, semC, '-o', 'Color', [0.2 0.2 0.2], ...
        'MarkerFaceColor', [0.2 0.2 0.2], 'LineWidth', 2.2, 'MarkerSize', 7);
    hM = errorbar(1:4, muM, semM, '-s', 'Color', [0.8 0.15 0.15], ...
        'MarkerFaceColor', [0.8 0.15 0.15], 'LineWidth', 2.2, 'MarkerSize', 7);
    
    xlim([0.7, 4.3]);
    ylim([yMinShared, yMaxShared]);
    xticks(1:4);
    xticklabels(orderedLabels);
    
    cleanTitle = strrep(variableName{ii}, 'Matrix', '');
    title(cleanTitle, 'Interpreter', 'none');
    
    if ii == 1
        ylabel('Frequency-Averaged \sigma');
        legend([hC, hM], {'Control', 'Migraine'}, 'Location', 'best', 'Box', 'off');
    end
    
    box off;
    set(gca, 'TickDir', 'out', 'FontSize', 12);
    hold off;
end

% Initialize Rank Order and Between-Group Difference figures
fig1 = figure('Position', [130, 130, 800, 400], 'Name', 'Rank Order Effects', 'Color', 'w');
fig2 = figure('Position', [160, 160, 900, 450], 'Name', 'Between-Group Difference', 'Color', 'w');

for ii = 1:length(variableName)
    
    ctrl_avg = paramData{ii}.ctrl_avg;
    migr_avg = paramData{ii}.migr_avg;
    
    nCtrl = size(ctrl_avg, 1);
    nMigr = size(migr_avg, 1);
    
    % ---------------------------------------------------------------------
    % PART A: RANK ORDER ANALYSIS (Spearman's Rho)
    % ---------------------------------------------------------------------
    % The hypothesized rank order of the conditions strictly maps 
    % to the sequence extracted below: LL/LC, LL/HC, HL/LC, HL/HC
    condition_ranks = [1; 2; 3; 4];
    
    rho_ctrl = zeros(nCtrl, 1);
    rho_migr = zeros(nMigr, 1);
    
    % Calculate Spearman rank correlation for each Control subject
    for s = 1:nCtrl
        % Extract data in order: LL/LC, LL/HC, HL/LC, HL/HC
        % Dim 2 = contrast (1:Low, 2:High), Dim 3 = light (1:Low, 2:High)
        subj_data = [ctrl_avg(s,1,1); ctrl_avg(s,2,1); ctrl_avg(s,1,2); ctrl_avg(s,2,2)];
        rho_ctrl(s) = corr(condition_ranks, subj_data, 'Type', 'Spearman');
    end
    
    % Calculate Spearman rank correlation for each Migraine subject
    for s = 1:nMigr
        subj_data = [migr_avg(s,1,1); migr_avg(s,2,1); migr_avg(s,1,2); migr_avg(s,2,2)];
        rho_migr(s) = corr(condition_ranks, subj_data, 'Type', 'Spearman');
    end
    
    % Compare the trend scores between groups using a two-tailed Wilcoxon rank-sum test
    [p_value, ~, ~] = ranksum(rho_migr, rho_ctrl, 'tail', 'both');
    
    % Display statistical results in command window
    fprintf(['**** ' variableName{ii} ' ****\n']);
    fprintf('Median Spearman rho (Control): %.3f\n', median(rho_ctrl));
    fprintf('Median Spearman rho (Migraine): %.3f\n', median(rho_migr));
    fprintf('Mann-Whitney U test p-value (two-tailed): %.4f\n\n', p_value);
    
    % Plot Fig 1: Rank Order Swarmcharts
    figure(fig1);
    subplot(1, 2, ii);
    hold on;
    
    x_ctrl = ones(nCtrl, 1);
    x_migr = 2 * ones(nMigr, 1);
    
    swarmchart(x_ctrl, rho_ctrl, 40, [0.4 0.4 0.4], 'filled', 'MarkerFaceAlpha', 0.6, 'XJitterWidth', 0.4);
    swarmchart(x_migr, rho_migr, 40, [0.8 0.2 0.2], 'filled', 'MarkerFaceAlpha', 0.6, 'XJitterWidth', 0.4);
    
    plot([0.7 1.3], [median(rho_ctrl) median(rho_ctrl)], 'k-', 'LineWidth', 2.5);
    plot([1.7 2.3], [median(rho_migr) median(rho_migr)], 'r-', 'LineWidth', 2.5);
    
    xlim([0.5, 2.5]);
    ylim([-1.1, 1.1]);
    xticks([1 2]);
    xticklabels({'Control', 'Migraine'});
    
    cleanTitle = strrep(variableName{ii}, 'Matrix', '');
    title(cleanTitle, 'Interpreter', 'none');
    
    if ii == 1
        ylabel('Spearman''s \rho (Trend Score)');
    end
    
    box off;
    set(gca, 'TickDir', 'out', 'FontSize', 12);
    yline(0, '--k', 'Color', [0.7 0.7 0.7]);
    hold off;
    
    % ---------------------------------------------------------------------
    % PART B: DIFFERENCE IN MEANS PLOT (Migraine - Control)
    % ---------------------------------------------------------------------
    ctrl_ordered = paramData{ii}.ctrl_ordered;
    migr_ordered = paramData{ii}.migr_ordered;
    
    % Calculate Group Difference and SEM of the Difference
    diff_mu = mean(migr_ordered, 1) - mean(ctrl_ordered, 1);
    
    sem_ctrl = std(ctrl_ordered, 0, 1) / sqrt(nCtrl);
    sem_migr = std(migr_ordered, 0, 1) / sqrt(nMigr);
    diff_sem = sqrt(sem_migr.^2 + sem_ctrl.^2);
    
    % Plot Fig 2: Difference Lines
    figure(fig2);
    subplot(1, 2, ii);
    hold on;
    
    % Compute symmetric y-limits around 0 (with a small buffer)
    maxBound = max(abs([diff_mu - diff_sem, diff_mu + diff_sem]), [], 'all');
    if isempty(maxBound) || isnan(maxBound) || maxBound == 0
        maxBound = 0.5;
    end
    yBound = ceil(maxBound * 10) / 10;
    ylim([-yBound, yBound]);
    xlim([0.5, 4.5]);
    
    % Transparent gray rectangle above 0: Control more sensitive (Migraine - Control > 0)
    hGray = patch([0.5, 4.5, 4.5, 0.5], [0, 0, yBound, yBound], ...
        [0.75, 0.75, 0.75], 'FaceAlpha', 0.28, 'EdgeColor', 'none');
    
    % Transparent red rectangle below 0: Migraine more sensitive (Migraine - Control < 0)
    hRed = patch([0.5, 4.5, 4.5, 0.5], [-yBound, -yBound, 0, 0], ...
        [0.85, 0.20, 0.20], 'FaceAlpha', 0.22, 'EdgeColor', 'none');
    
    % Keep background rectangles behind the zero line and errorbar plot
    uistack([hGray, hRed], 'bottom');
    
    yline(0, '--k', 'Color', [0.7 0.7 0.7], 'LineWidth', 1.5);
    
    errorbar(1:4, diff_mu, diff_sem, '-o', ...
        'Color', [0.15 0.15 0.15], 'MarkerFaceColor', [0.15 0.15 0.15], ...
        'LineWidth', 2, 'MarkerSize', 8, 'CapSize', 0);
    
    xlim([0.5, 4.5]);
    xticks(1:4);
    xticklabels(orderedLabels);
    
    title(cleanTitle, 'Interpreter', 'none', 'FontSize', 14);
    
    if ii == 1
        ylabel('\Delta Mean (Migraine - Control) \pm SEM');
    end
    
    box off;
    set(gca, 'TickDir', 'out', 'FontSize', 12, 'Layer', 'top');
    hold off;
    
end