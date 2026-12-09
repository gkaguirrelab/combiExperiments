function PlotIndividualVarOneDir(fourierFitResults, options)

arguments
    fourierFitResults
    options.directionLabel = 'LminusM'
    options.contrastLabel = 'Max'
    options.lowAlpha = 0.35
end

dirName = options.directionLabel;
conName = options.contrastLabel;
conStruct = fourierFitResults.(dirName).(conName);

% Extract primary contrast (index 1 if multi-element/column/row)
[vals, sem, phaseVals] = extractContrastSeries(conStruct, 1);
signSet = sign(wrapToPi(phaseVals + pi/2));
signedVals = vals .* signSet;

% Order subjects by primary effect size (smallest to largest)
[sortedVals, sortIdx] = sort(signedVals, 'ascend');
sortedSEM = sem(sortIdx);
xPos = 1:numel(sortedVals);

% Make the figure window narrow
figure('WindowStyle', 'normal', 'Position', [100, 100, 320, 450]);
yline(0, '--k');
hold on


% Primary contrast error bars and filled red dots
h = errorbar(xPos, sortedVals, sortedSEM, sortedSEM, 'o');
h.CapSize = 0;
h.MarkerFaceColor = [1 0 0];
h.MarkerEdgeColor = 'w';
h.MarkerSize = 12;
h.Color = [0.5 0.5 0.5];
h.LineWidth = 2;

xlim([0.5, numel(sortedVals) + 0.5]);
ylim([-0.05, 0.3]);
box off

% Remove participant IDs / x-axis tick labels
xticks([]);
xlabel('Subjects (ordered by effect size)');

ylabel([dirName ' response amplitude']);
title([dirName ' (' conName ')'], 'Interpreter', 'none');

ax = gca;
ax.TickDir = 'out';
ax.YTick = [0, 0.15, 0.3];
pbaspect([0.5, 1, 1]);

end

function [ampVec, semVec, phaseVec] = extractContrastSeries(s, conIdx)
    ampVec = pickSeries(s.amplitude, conIdx);
    semVec = pickSeries(s.amplitudeSEM, conIdx);
    phaseVec = pickSeries(s.phase, conIdx);
end

function vec = pickSeries(fieldVal, conIdx)
    if iscell(fieldVal)
        if numel(fieldVal) >= conIdx
            vec = fieldVal{conIdx}(:);
        else
            vec = [];
        end
    elseif ismatrix(fieldVal) && size(fieldVal, 2) >= conIdx && size(fieldVal, 1) > 1
        % Subjects in rows, contrasts in columns
        vec = fieldVal(:, conIdx);
    elseif ismatrix(fieldVal) && size(fieldVal, 1) >= conIdx && size(fieldVal, 2) > 1
        % Contrasts in rows, subjects in columns
        vec = fieldVal(conIdx, :)';
    elseif conIdx == 1
        vec = fieldVal(:);
    else
        vec = [];
    end
end