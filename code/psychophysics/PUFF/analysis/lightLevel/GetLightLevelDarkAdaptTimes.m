dropBoxBaseDir=getpref('combiExperiments','dropboxBaseDir');
dropBoxSubDir='BLNK_data';
projectName='PuffLight';
experimentName = 'lightLevel';

subjectList = {
    'BLNK_1001'
    'BLNK_1002'
    'BLNK_1003'
    'BLNK_1004'
    'BLNK_1005'
    'BLNK_1006'
    'BLNK_1007'
    'BLNK_1008'
    'BLNK_1009'
    'BLNK_1010'};

dataDir = fullfile(...
    dropBoxBaseDir,...
    dropBoxSubDir,...,
    projectName,...
    experimentName);

for ii = 1:length(subjectList)

    fileName = fullfile(dataDir,subjectList{ii},[subjectList{ii} '_lightLevel_direction-LightFlux.mat']);
    load(fileName,'psychObj');

    ITIs(ii,:) = diff([psychObj.trialData.trialStartTime]);

end

meanITI = mean(seconds(mean(ITIs,2)));
sdITI = std(seconds(mean(ITIs,2)));

fprintf('The mean (±SD) ITI across participants was %2.1fs ± %2.1f\n',meanITI,sdITI);