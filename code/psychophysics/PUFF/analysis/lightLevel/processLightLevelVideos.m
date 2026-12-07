% Create plots related to the "light level" experiment. In this experiment,
% participants observed a binocular uniform field. The field started dark,
% and then illuminated to one of 5, log-spaced light levels. While the
% light was on, the subject monitored for an infrequent diming of the light
% to which they were to make a button response. Each trial was 30 seconds
% total, including the initial 1 second dark period. There were a total of
% 26 trials presented in a counter-balanced order of illuminance (first
% trial discarded to achieve counter-balance).
%

clear
close all

% Do we want to plot individual time-series examples?
plotSubjectTimeSeriesFlag = false;

% Properties of the subjects and source data
subjectIDs = {...
    'BLNK_1001','BLNK_1002','BLNK_1003',...
    'BLNK_1004','BLNK_1005','BLNK_1006',...
    'BLNK_1007','BLNK_1008','BLNK_1009',...
    'BLNK_1010'};
projectName = 'PuffLight';
experimentName = 'lightLevel';
direction = 'LightFlux';
whichSequence = 1;

% Define some properties of the experiment
contrastLevels = [0.0375,0.075,0.15,0.30,0.6];
nLevels = length(contrastLevels);

% Define how we handle the time series.
% Initial dark period: 0s to 1s (frames 1:fps); stimulus onset at frame fps+1
% Dazzle window: stimulus onset to +5s after onset (fps+1 : fps*6)
% Sustained window: +5s after onset to end of trial (fps*6+1 : fps*30-1)
fps = 180;
allFrameRange = 1:fps*30-1;
startFrameRange = 1:fps;
dataFrameRange = fps+1:fps*30-1;
dazzleFrameRange = fps+1:fps*6;
sustainedFrameRange = fps*6+1:fps*30-1;

% Start frame for the time-course plot (260; we think this is Geoff's guess
% as to when the stimulus started)
timeCourseStartFrame = 260;

% Get the path to the data files
dropboxBaseDir = getpref('combiExperiments','dropboxBaseDir');

% Prepare the photophic luminance function
load('T_xyz1931.mat','T_xyz1931','S_xyz1931');

% Hard-code the deBruijn sequences we will use to define the stimulus order
% across blocks. In all cases, the sequence begins with the middle
% intensity stimulus. The first trial is repeated, allowing us to discard
% the first trial and have a fully counter-balanced sequence.
sequenceSet{1} = [3,3,1,4,5,5,4,1,2,3,2,2,1,5,3,4,4,3,5,2,4,2,5,1,1,3];
sequenceSet{2} = [3,3,2,5,3,5,2,4,3,4,1,1,5,1,3,1,2,2,1,4,4,5,5,4,2,3];
sequenceSet{3} = [3,3,4,2,5,3,2,4,5,1,4,1,1,5,4,4,3,5,5,2,1,2,2,3,1,3];
sequenceSet{4} = [3,3,1,4,5,1,2,2,3,2,1,3,4,2,4,4,3,5,2,5,5,4,1,1,5,3];

% All subjects just did the first sequence
thisSequence = sequenceSet{whichSequence};

% Define the variables and temporal support for the data
dataVecsPalp = nan(length(subjectIDs),5,5,5800);
dataVecsAdj = nan(length(subjectIDs),5,5,5800);
dataVecsPupil = nan(length(subjectIDs),5,5,5800);
t = 0:1/fps:(5800-1)/fps;

% Define a sigmoid fitting function for later figure creation
mySigFit = @(x,p) 1 ./ (1 + exp(-p(2).*(x-p(1))));

% Define an exponential fitting function for later figure creation
myExpFit = @(x,p) p(1) - p(2).*exp(-p(3).*x);

% Set up some options to keep fmincon quiet
optsFmincon = optimset('fmincon');
optsFmincon.Display = 'off';


%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Behavioral performance %%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%


% Loop over the data files
for subIdx = 1:length(subjectIDs)

    % This subject ID
    subjectID = subjectIDs{subIdx};

    % Load the psychometric object
    dataDir = fullfile(dropboxBaseDir,'BLNK_data',projectName,'lightLevel',subjectID);
    fileName = [subjectID '_lightLevel_direction-LightFlux.mat'];
    load(fullfile(dataDir,fileName),'psychObj');

    % The proportion correct on the detection task, and  the trials in
    % which any missed events occured
    nDetectTrialsBySub(subIdx) = length([psychObj.trialData.detected]);
    proportionDetectBySub(subIdx) = sum([psychObj.trialData.detected])/length([psychObj.trialData.detected]);
    trialIdxWithMissedDetectionsBySub{subIdx} = find(arrayfun(@(x) any(x.detected==0),psychObj.trialData));
end

% Report the stats
fprintf('Each subject was presented an average of %2.0f detection events across all trials.\n',mean(nDetectTrialsBySub));
fprintf('Mean (across subject) detection performance in the lightLevel test was %2.2f \n',mean(proportionDetectBySub));
fprintf('    with a range of %2.2f to %2.2f\n',min(proportionDetectBySub),max(proportionDetectBySub));



%%%%%%%%%%%%%%%%%%%%%%
%% LOAD AND PROCESS %%
%%%%%%%%%%%%%%%%%%%%%%

% Pre-allocate the parameter tracking matrices (sustained +5s to end, dazzle onset to +5s)
subjectFitParams = nan(length(subjectIDs), 2);
dazzleFitParams = nan(length(subjectIDs), 2);

% Loop over the data files
for subIdx = 1:length(subjectIDs)

    % This subject ID
    subjectID = subjectIDs{subIdx};

    % Derive the max illuminance for the data for this subject during the
    % lightLevel experiment by examining the modResult. We obtain the SPD
    % for the maximum positive modulation, calculate the luminance, and
    % then convert to illuminance for this hemi-field stimulus by
    % multiplying by pi.
    dataDir = fullfile(dropboxBaseDir,'BLNK_data',projectName,'lightLevel',subjectID);
    load(fullfile(dataDir,'modResult_LightFlux.mat'),'modResult');
    posModSPD = modResult.positiveModulationSPD;
    wavelengthsNm = modResult.wavelengthsNm;
    S = WlsToS(wavelengthsNm);
    T_xyz = SplineCmf(S_xyz1931,683*T_xyz1931,S);
    maxLuxBySub_lightLevel(subIdx) = T_xyz(2,:)*posModSPD*pi;

    % Now do the same for the background illuminance of the modulate
    % experiment. One of the lightLevel participants did not return for the
    % modulate experiment, so we detect their missing measurement and skip.
    dataDir = fullfile(dropboxBaseDir,'BLNK_data',projectName,'modulate',subjectID);
    if isfile(fullfile(dataDir,'modResult_LightFlux.mat'))
        load(fullfile(dataDir,'modResult_LightFlux.mat'),'modResult');
        backgroundSPD = modResult.backgroundSPD;
        wavelengthsNm = modResult.wavelengthsNm;
        S = WlsToS(wavelengthsNm);
        T_xyz = SplineCmf(S_xyz1931,683*T_xyz1931,S);
        bgLuxBySub_modulate(subIdx) = T_xyz(2,:)*backgroundSPD*pi;
    else
        bgLuxBySub_modulate(subIdx) = nan;
    end

    % Save an example light flux modResult from the modulate experiment to
    % use later
    modResultLF_modulate = modResult;

    % Prepare to loop over trials and assemble the time-series data
    contrastCounter = zeros(size(contrastLevels));
    for tt = 1:length(thisSequence)-1

        % We discard the first of the 26 trials. Also, the trial counter
        % was off by one for subject gka. Handle all this here.
        switch subjectID
            case 'HERO_gka'
                trialIdx = tt+2;
                contrastIdx = thisSequence(trialIdx-1);
            otherwise
                trialIdx = tt+1;
                contrastIdx = thisSequence(trialIdx);
        end

        % Get the contrast
        contrastLevel = contrastLevels(contrastIdx);

        % Increment the contrast counter
        contrastCounter(contrastIdx) = contrastCounter(contrastIdx)+1;

        % Directory
        dataDir = fullfile(dropboxBaseDir,'BLNK_analysis',projectName,experimentName,subjectID);

        % Filename
        fileName = sprintf( [subjectID '_' experimentName ...
            '_direction-' direction '_sequence-%d' ...
            '_contrast-%2.2f_trial-%03d_side-R_eye_features.mat'],...
            whichSequence, contrastLevel, trialIdx);

        % Load the data
        load(fullfile(dataDir,fileName));

        % Handle the new vs. old Zach style for storing these data
        if isfield(eye_features,'eye_features')
            eye_features = eye_features.eye_features;
        end

        % Extract the upper and lower lid to calculate the height of the
        % palpebral fissure over time, and the pupil diameter
        nTimePoints = length(eye_features);
        palpFissureHeight = nan(1,nTimePoints);
        pupilDiameter = nan(1,nTimePoints);

        % Loop over the time points and extract palpebral fissure size and
        % pupil diameter
        for pp = 1:nTimePoints
            xVals = eye_features{pp}.eyelids.eyelid_x;
            lidUpper = eye_features{pp}.eyelids.eyelid_up_y;
            lidLower = eye_features{pp}.eyelids.eyelid_lo_y;
            [~,xIdx] = min(abs(xVals-mean(xVals)));
            val = lidLower(xIdx) - lidUpper(xIdx);
            if val > 0 && val < 100
                palpFissureHeight(pp) = val;
            end
            pupilDiameter(pp) = eye_features{pp}.pupil.diameter;
        end

        % Store the vecs
        dataVecsPalp(subIdx,contrastIdx,contrastCounter(contrastIdx),1:nTimePoints) = palpFissureHeight;
        dataVecsPupil(subIdx,contrastIdx,contrastCounter(contrastIdx),1:nTimePoints) = pupilDiameter;

    end

    % Obtain the median, max and min palpebral fissure width during the
    % recording. The max will likely occur during the dark period (but is
    % not required to be so).
    vals = squeeze(dataVecsPalp(subIdx,1,:,allFrameRange));
    openVal = median(max(vals,[],2,'omitmissing'));
    closedVal = min(vals(:),[],'omitmissing');
    widthVal = openVal - closedVal;

    % For each trial, convert the data vector to proportion closure, and
    % compute mean closure for dazzle (onset to +5s) and sustained (+5s to end)
    for ll = 1:length(contrastLevels)
        tmpSustainedCloseVals = nan(1,contrastCounter(ll));
        tmpDazzleCloseVals = nan(1,contrastCounter(ll));
        for rr = 1:contrastCounter(ll)
            vec = squeeze(dataVecsPalp(subIdx,ll,rr,:));
            goodIdx = ~isnan(vec);
            dataVecsAdj(subIdx,ll,rr,goodIdx) = 1 - (vec(goodIdx)-closedVal) / widthVal;

            adjVec = squeeze(dataVecsAdj(subIdx,ll,rr,:));
            tmpSustainedCloseVals(rr) = mean(adjVec(sustainedFrameRange),'omitmissing');
            tmpDazzleCloseVals(rr) = mean(adjVec(dazzleFrameRange),'omitmissing');
        end

        % Sustained (+5s from onset to end) mean and SEM per subject and light level
        palpCloseMean(subIdx,ll) = mean(tmpSustainedCloseVals,'omitmissing');
        [~,exampleTrialIdx(subIdx,ll)] = min(abs(tmpSustainedCloseVals - palpCloseMean(subIdx,ll)));
        palpCloseSEM(subIdx,ll) = std(tmpSustainedCloseVals,'omitmissing')/sqrt(sum(~isnan(tmpSustainedCloseVals)));

        % Dazzle (onset to +5s) mean and SEM per subject and light level
        dazzleCloseMean(subIdx,ll) = mean(tmpDazzleCloseVals,'omitmissing');
        dazzleCloseSEM(subIdx,ll) = std(tmpDazzleCloseVals,'omitmissing')/sqrt(sum(~isnan(tmpDazzleCloseVals)));
    end

    if plotSubjectTimeSeriesFlag
        figure
        for ll = 1:5
            subplot(2,3,ll)
            plot(t(allFrameRange),1-squeeze(dataVecsAdj(subIdx,ll,exampleTrialIdx(subIdx,ll),allFrameRange)),'-','Color',[0.5 0.5 0.5])
            hold on
            xline(200/fps, '--r');
            ylim([0,1]);
            ylabel('Proportion open');
            xlabel('time [secs]');
        end
        drawnow
    end

    % Subject-specific illuminance levels for threshold fits
    subIlluminanceLevels = contrastLevels * maxLuxBySub_lightLevel(subIdx);

    % Sustained (+5s from onset to end) threshold fit for this subject
    validSust = ~isnan(palpCloseMean(subIdx,:));
    myObjRecalcSust = @(p_temp) norm(palpCloseMean(subIdx,validSust) - ...
        mySigFit(log10(subIlluminanceLevels(validSust)), p_temp));
    p_recalc_sust = fmincon(myObjRecalcSust,[1 3],[],[],[],[],[],[],[],optsFmincon);
    subjectFitParams(subIdx,1) = p_recalc_sust(1); % 50% Threshold (log10 lux)
    subjectFitParams(subIdx,2) = p_recalc_sust(2); % Slope

    % Dazzle (onset to +5s) threshold fit for this subject
    validDazz = ~isnan(dazzleCloseMean(subIdx,:));
    myObjRecalcDazz = @(p_temp) norm(dazzleCloseMean(subIdx,validDazz) - ...
        mySigFit(log10(subIlluminanceLevels(validDazz)), p_temp));
    p_recalc_dazz = fmincon(myObjRecalcDazz,[1 3],[],[],[],[],[],[],[],optsFmincon);
    dazzleFitParams(subIdx,1) = p_recalc_dazz(1); % 50% Threshold (log10 lux)
    dazzleFitParams(subIdx,2) = p_recalc_dazz(2); % Slope

end

% Calculate mean across subject illuminance of the stimuli for each of the
% contrast levels
illuminanceLevels = contrastLevels * mean(maxLuxBySub_lightLevel);

% Calculate mean across subject illuminance of the background used for the
% modulate experiment
bgLuxMean_modulate = mean(bgLuxBySub_modulate,'omitmissing');

% Order subjects numerically (1 through N) for individual tiled plots
subjectPlotOrder = 1:length(subjectIDs);



%%%%%%%%%%%%%
%% FIGURES %%
%%%%%%%%%%%%%


%% 1. Sustained (+5s from onset to end) average across-subject response function with sigmoid fit
figure('Position', [100 100 300 300])

meanData = mean(palpCloseMean,'omitmissing');
semData = std(palpCloseMean,'omitmissing')./sqrt(sum(~isnan(palpCloseMean),1));

myObj = @(p) norm(meanData - mySigFit(log10(illuminanceLevels),p));
p = fmincon(myObj,[1 3],[],[],[],[],[],[],[],optsFmincon);

fprintf('Sustained (+5s from onset to end) Group 50%% Threshold: %.2f lux (%.4f log10 lux)\n\n', 10^p(1), p(1));

for ii = 1:length(illuminanceLevels)
    plot([log10(illuminanceLevels(ii)), log10(illuminanceLevels(ii))],...
        [meanData(ii)-2*semData(ii), meanData(ii)+2*semData(ii)],...
        '-','Color',[0.5 0.5 0.5],'LineWidth',3);
    hold on
end

xFit = 0:0.1:6;
yFit = mySigFit(xFit,p);
plot(xFit,yFit,'Color',[0.5 0.5 0.5],'LineWidth',1);
plot(log10(illuminanceLevels),meanData,'.k','MarkerSize',25);

ylim([0 1]);
box off
set(gca, 'TickDir', 'out')
xlabel('log_1_0 lux');
ylabel('Proportion eye closure');
set(gca, 'XTick', [0 2 4 6])
set(gca, 'YTick', [0 0.5 1])
text(4,0.15,'±2SEM');
title('Sustained (+5s to end) Group','Interpreter','none');


%% 2. Illustration of the modulate background on the sustained squint function
contrastToShow = 0.4;
figure('Position', [100 100 300 300])
plot(xFit,yFit,':','Color',[0.5,0.5,0.5],'LineWidth',1);
hold on
xVal = log10(bgLuxMean_modulate);
yVal = mySigFit(xVal,p);
plot([xVal xVal],[0 yVal],'-','Color',[0.5 0.5 0.5],'LineWidth',1.5);
plot([0 xVal],[yVal yVal],'-','Color',[0.5 0.5 0.5],'LineWidth',1.5);

xVal = log10(bgLuxMean_modulate*(1+contrastToShow));
yVal = mySigFit(xVal,p);
plot([xVal xVal],[0 yVal],'--k','LineWidth',1);
plot([0 xVal],[yVal yVal],'--k','LineWidth',1);

xVal = log10(bgLuxMean_modulate*(1-contrastToShow));
yVal = mySigFit(xVal,p);
plot([xVal xVal],[0 yVal],'--r','LineWidth',1);
plot([0 xVal],[yVal yVal],'--r','LineWidth',1);

ylim([0 1]);
box off
set(gca, 'TickDir', 'out')
xlabel('log_1_0 lux');
ylabel('Proportion eye closure');
set(gca, 'XTick', [0 2 4 6])
set(gca, 'YTick', [0 0.5 1])


%% 3. Sustained (+5s from onset to end) per-subject response function with sigmoid fit
figure('Position', [100 100 900 700])
tiledlayout(3,4,'TileSpacing','compact');

pSubSust = nan(length(subjectIDs), 2);

for ss = 1:length(subjectPlotOrder)
    subIdx = subjectPlotOrder(ss);
    nexttile(ss);

    validIdx = ~isnan(palpCloseMean(subIdx,:));
    myObj = @(p_sub) norm(palpCloseMean(subIdx,validIdx) - ...
        mySigFit(log10(illuminanceLevels(validIdx)), p_sub));
    pSubSust(subIdx,:) = fmincon(myObj,[1 3],[],[],[],[],[],[],[],optsFmincon);

    for ii = 1:length(illuminanceLevels)
        plot([log10(illuminanceLevels(ii)), log10(illuminanceLevels(ii))],...
            [palpCloseMean(subIdx,ii)-2*palpCloseSEM(subIdx,ii), palpCloseMean(subIdx,ii)+2*palpCloseSEM(subIdx,ii)],...
            '-','Color',[0.5 0.5 0.5],'LineWidth',1.5);
        hold on
    end
    yFitSub = mySigFit(xFit,pSubSust(subIdx,:));
    plot(xFit,yFitSub,'-r');
    plot(log10(illuminanceLevels),palpCloseMean(subIdx,:),'.k','MarkerSize',10);
    ylim([0 1]);
    box off
    axis square
    set(gca, 'TickDir', 'out')
    if ss == 1
        xlabel('log_1_0 lux');
        ylabel('Proportion closed');
        set(gca, 'XTick', [0 2 4 6])
        set(gca, 'YTick', [0 0.5 1])
        text(4,0.15,'±2SEM');
    else
        set(gca, 'XTickLabel', [])
        set(gca, 'YTickLabel', [])
        set(gca,'xtick',[])
        set(gca,'ytick',[])
    end
    title(subjectIDs{subIdx},'Interpreter','none');
end
sgtitle('Sustained (+5s to end) Per-Subject Thresholds','Interpreter','none');


%% 4. Dazzle (onset to +5s) average across-subject response function with sigmoid fit
figure('Position', [100 100 300 300])

dazzleMeanData = mean(dazzleCloseMean,'omitmissing');
dazzleSemData = std(dazzleCloseMean,'omitmissing')./sqrt(sum(~isnan(dazzleCloseMean),1));

myObjDazz = @(p_d) norm(dazzleMeanData - mySigFit(log10(illuminanceLevels),p_d));
pDazzGroup = fmincon(myObjDazz,[1 3],[],[],[],[],[],[],[],optsFmincon);

fprintf('Dazzle (onset to +5s) Group 50%% Threshold: %.2f lux (%.4f log10 lux)\n\n', 10^pDazzGroup(1), pDazzGroup(1));

for ii = 1:length(illuminanceLevels)
    plot([log10(illuminanceLevels(ii)), log10(illuminanceLevels(ii))],...
        [dazzleMeanData(ii)-2*dazzleSemData(ii), dazzleMeanData(ii)+2*dazzleSemData(ii)],...
        '-','Color',[0.5 0.5 0.5],'LineWidth',3);
    hold on
end

yFitDazzGroup = mySigFit(xFit,pDazzGroup);
plot(xFit,yFitDazzGroup,'Color',[0.5 0.5 0.5],'LineWidth',1);
plot(log10(illuminanceLevels),dazzleMeanData,'.k','MarkerSize',25);

ylim([0 1]);
box off
set(gca, 'TickDir', 'out')
xlabel('log_1_0 lux');
ylabel('Proportion eye closure');
set(gca, 'XTick', [0 2 4 6])
set(gca, 'YTick', [0 0.5 1])
text(4,0.15,'±2SEM');
title('Dazzle (onset to +5s) Group','Interpreter','none');


%% 5. Dazzle (onset to +5s) per-subject response function with sigmoid fit
figure('Position', [100 100 900 700])
tiledlayout(3,4,'TileSpacing','compact');

pSubDazz = nan(length(subjectIDs), 2);

for ss = 1:length(subjectPlotOrder)
    subIdx = subjectPlotOrder(ss);
    nexttile(ss);

    validIdx = ~isnan(dazzleCloseMean(subIdx,:));
    myObjDazzSub = @(p_sub) norm(dazzleCloseMean(subIdx,validIdx) - ...
        mySigFit(log10(illuminanceLevels(validIdx)), p_sub));
    pSubDazz(subIdx,:) = fmincon(myObjDazzSub,[1 3],[],[],[],[],[],[],[],optsFmincon);

    for ii = 1:length(illuminanceLevels)
        plot([log10(illuminanceLevels(ii)), log10(illuminanceLevels(ii))],...
            [dazzleCloseMean(subIdx,ii)-2*dazzleCloseSEM(subIdx,ii), dazzleCloseMean(subIdx,ii)+2*dazzleCloseSEM(subIdx,ii)],...
            '-','Color',[0.5 0.5 0.5],'LineWidth',1.5);
        hold on
    end
    yFitDazzSub = mySigFit(xFit,pSubDazz(subIdx,:));
    plot(xFit,yFitDazzSub,'-r');
    plot(log10(illuminanceLevels),dazzleCloseMean(subIdx,:),'.k','MarkerSize',10);
    ylim([0 1]);
    box off
    axis square
    set(gca, 'TickDir', 'out')
    if ss == 1
        xlabel('log_1_0 lux');
        ylabel('Proportion closed');
        set(gca, 'XTick', [0 2 4 6])
        set(gca, 'YTick', [0 0.5 1])
        text(4,0.15,'±2SEM');
    else
        set(gca, 'XTickLabel', [])
        set(gca, 'YTickLabel', [])
        set(gca,'xtick',[])
        set(gca,'ytick',[])
    end
    title(subjectIDs{subIdx},'Interpreter','none');
end
sgtitle('Dazzle (onset to +5s) Per-Subject Thresholds','Interpreter','none');


%% 6. Time-course of eye opening across subjects (with vertical line at 5s)
figure('Position', [100 100 500 300])

for ll = 1:nLevels
    for ss = 1:length(subjectIDs)
        dataMatrix = squeeze(dataVecsAdj(ss,ll,:,:));
        for rr = 1:size(dataMatrix,1)
            dataMatrix(rr,:) = smoothdata(dataMatrix(rr,:),'movmedian',10);
        end
        dataSub(ss,:) = smoothdata(mean(dataMatrix,'omitmissing'),'movmedian',1);
    end
    yVec = 1-smoothdata(mean(dataSub,'omitmissing'),'movmedian',1);
    yVec = yVec(timeCourseStartFrame:5500);
    xVec = t(timeCourseStartFrame:5500)-t(timeCourseStartFrame);
    t5idx = find(xVec>5,1);
    plot(xVec,yVec,'.','Color',[0.5 0.5 0.5]);
    hold on
    myObjExp = @(p_exp) norm(yVec(1:t5idx)-myExpFit(xVec(1:t5idx),p_exp));
    pExp = fmincon(myObjExp,[1 1 1],[],[],[],[],[],[],[],optsFmincon);
    xFitExp = xVec(1):diff(xVec(1:2)):xVec(t5idx);
    yExpFit = myExpFit(xFitExp,pExp);
    plot(xFitExp,yExpFit,'-r','LineWidth',1.5);
    coef(ll,:) = polyfit(xVec(t5idx:end),yVec(t5idx:end),1);
    yFitLin = polyval(coef(ll,:),xVec(t5idx:end));
    yFitLin = yFitLin - yFitLin(1) + yExpFit(end);
    plot(xVec(t5idx:end),yFitLin,'-r','LineWidth',1.5);
end
xline(5, '--k', 'LineWidth', 1);
ylim([0 1]);
box off
xlabel('Time [s]');
ylabel('Proportion eye open');
set(gca,'TickDir','out');
set(gca,'YTick',[0 0.5 1]);

fprintf('\n--- Individual Participant Sustained (+5s from onset to end) Sigmoid Parameters ---\n');
fprintf('%-12s | %-18s | %-10s\n', 'Subject ID', '50% Threshold', 'Slope');
fprintf('----------------------------------------------------\n');
for ss = 1:length(subjectIDs)
    threshLuxSust = 10 ^ subjectFitParams(ss,1);
    fprintf('%-12s | %12.2f lux   | %-10.4f\n', subjectIDs{ss}, threshLuxSust, subjectFitParams(ss,2));
end
fprintf('----------------------------------------------------\n');

fprintf('\n--- Individual Participant Dazzle (onset to +5s) Sigmoid Parameters ---\n');
fprintf('%-12s | %-18s | %-10s\n', 'Subject ID', '50% Threshold', 'Slope');
fprintf('----------------------------------------------------\n');
for ss = 1:length(subjectIDs)
    threshLuxDazz = 10 ^ dazzleFitParams(ss,1);
    fprintf('%-12s | %12.2f lux   | %-10.4f\n', subjectIDs{ss}, threshLuxDazz, dazzleFitParams(ss,2));
end
fprintf('----------------------------------------------------\n');