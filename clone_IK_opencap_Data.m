clear
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%% Clone OpenCap Data with Other Video-based Markerless Solution       %%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

% This script adds markerless Inverse Kinematics (IK) results 
% (e.g., from moverse or CameraHMR) to an existing OpenCap results folder. 
%
% REQUIREMENTS:
% - The script expects *.trc files from the new markerless solution 
%   (e.g., CameraHMR) stored inside the existing OpenCap folder structure.
% - These *.trc files must be in a subfolder named, for example,
%   "MarkerData_cameraHMR" or "MarkerData_moverse".
% - The original OpenCap results are stored in "MarkerData".
% - The suffix (e.g., "_cameraHMR", "_moverse") denotes that the 
%   *.trc results were generated with another markerless solution.
% - Conversion from SMPL output to *.trc can be done with:
%   https://github.com/bhorsak/SMPL-OBJ-Vertices-to-TRC-Converter.git
%
% FUNCTION:
% - Searches for "MarkerData_*" subfolders inside the OpenCap folder tree.
% - Creates a cloned copy of the original OpenCap root folder 
%   (tagged with e.g. "_cameraHMR").
% - Runs an OpenSim pipeline:
%     1. Scaling of the subject-specific model 
%     2. Inverse Kinematics for all dynamic trials
% - Produces comparable kinematics to OpenCap, using predefined setup files.
%
% -------------------------------------------------------------------------
% Written by: Brian Horsak (brian.horsak@fhstp.ac.at)
% Last updated: 03/2025 (bhorsak)
% -------------------------------------------------------------------------

%% === Set paths, nothing to do here ======================================
% Clean Matlab Path (optional)
restoredefaultpath

% Get path where start file is located on disc and set that as the repoPath
% Note that the start file needs to to located in its original location,
% within the repo top lvl folder.
tmpPath = mfilename('fullpath');
[repoPath, ~, ~] = fileparts(tmpPath);
repoPath = strcat(repoPath,'\');

% Paths to this repository (setup files and opensim executable).
repo.path2opensim = fullfile(repoPath, '\opensim');

% Add all repo subfolders to the Matlab path.
addpath(genpath(fullfile(repoPath)));


%% === User Settings - make your choices ==================================
opencapBaseFolder = 'C:\LocDat\GitHub\pipeline_clone_IK_from_opencap\data\OpenCapData_example_folder_0abcdefg-abcdefg';
dataTag = 'cameraHMR'; % tag attached to cloned base folder to denote difference to original folder. This is also the file search tag.

%% === Hardcoded settings =================================================

% Set model to use.
markerset = 'cameraHMR'; % 'moverse', 'cameraHMR'
usedModel = 'LaiUhlrich2022';

switch markerset
    case 'moverse'
        repo.path2genModel = fullfile(repoPath, '\setupFiles_moverse\LaiUhlrich2022.osim');
        repo.path2geometry = fullfile(repoPath, '\setupFiles_moverse\_Geometry');
        scaleTemplate = '\setup_Scaling_moverse.xml';
        markerSetPath = '\Moverse_noArms_MarkerSet.xml';
    case 'cameraHMR'
        repo.path2genModel = fullfile(repoPath, '\setupFiles_cameraHMR\LaiUhlrich2022.osim');
        repo.path2geometry = fullfile(repoPath, '\setupFiles_cameraHMR\_Geometry');
        scaleTemplate = '\setup_scaling_cameraHMR.xml';
        markerSetPath = '\markerset_cameraHMR.xml';
end

% Set name tags to identify static trials.
fileTagNeutral = 'neutral'; % specifies how the static trials is named, for OpenCap this is usually 'neutral.trc'

% Now add setup folder to matlab path.
repo.path2setupFiles = fullfile(repoPath, ['\setupFiles_', dataTag]);

%% === Find all paths with populating the folder 'MarkerData' =============

% Get a list of all subfolders in the root folder.
allSubfolders = dir(fullfile(opencapBaseFolder, '**', 'MarkerData'));

% Initialize an empty cell array to store paths.
matchingFolders = {};

% Loop through all found folders.
for k = 1:length(allSubfolders)
    % Check if it is a folder and its name matches exactly 'MarkerData'
    if allSubfolders(k).isdir && contains(allSubfolders(k).folder, 'MarkerData')
        % Get the full path of the folder.
        folderPath = fileparts(fullfile(allSubfolders(k).folder));

        % Store the full path in the result list.
        matchingFolders{end+1} = folderPath; %#ok<AGROW>
    end
end

% Retain only unique paths.
originalFolders = unique(matchingFolders);

%% === Now run the IK pipeline for all trials =============================

% Create path to cloned folder.
clonedBaseFolder = [opencapBaseFolder, '_', dataTag];

% Now iterate through original folders.
for j = 1 : length(originalFolders)

    % Set path to original OpenCap folder and the cloned folder.
    curr_OriginalFolder = originalFolders{j};
    curr_ClonedFolder = replace(curr_OriginalFolder, opencapBaseFolder, clonedBaseFolder);

    % Check if original folder is empty.
    files = dir(curr_OriginalFolder); % Get the list of files and folders
    files = files(~ismember({files.name}, {'.', '..'}));

    % Get body weight from yaml file.
    yamlFilePath = fullfile(curr_OriginalFolder, 'sessionMetadata.yaml');
    data = yaml.ReadYaml(yamlFilePath);
    trialData.BodyMass = data.mass_kg;

    % Create subfolder paths.
    clonedFolder = fullfile(curr_ClonedFolder, strcat('OpenSimData_', dataTag));
    path2setupFolder = fullfile(curr_ClonedFolder, strcat('OpenSimData_', dataTag, '\_input\'));
    path2markerSet = fullfile(path2setupFolder, markerSetPath);

    % Set start/stop to max to process full trial.
    trialData.startTime = 0;
    trialData.stopTime = 99;

    % Get dynamic trials from current root folder.
    fileList = dir(fullfile(curr_OriginalFolder, strcat('MarkerData_', dataTag), '*.trc'));

    filesDynamic = {}; % initialize cell
    for i = 1 : length(fileList)
        filesDynamic{i,1} = horzcat(fileList(i).folder,'\', fileList(i).name);
    end

    % Remove neutral from dynamic list.
    mask = ~contains(filesDynamic, fileTagNeutral);
    filesDynamic = filesDynamic(mask);

    % Get static trial from current folder.
    file =  dir(fullfile(curr_OriginalFolder, strcat('MarkerData_', dataTag), strcat(fileTagNeutral, '.trc')));
    path2Static = horzcat(file.folder,'\', file.name);

    % Proceed only if folder contains files.
    if ~isempty(filesDynamic)

        % Check if static is available.
        if ~isfile(path2Static)
            error('Warning no static trials found!');
        end

        % --- Create necessary clone folders ----------------------------------

        % Create working dir folder.
        if ~isfolder(clonedFolder)
            mkdir(clonedFolder);
        end

        % Copy input setup files to WD
        copyfile(repo.path2setupFiles, path2setupFolder);

        % Copy original Marker Folder.
        copyfile(fullfile(curr_OriginalFolder, strcat('MarkerData_', dataTag)), fullfile(curr_ClonedFolder, strcat('MarkerData_', dataTag)));

        % Create folder and set path to Model folder. This folder will contain the scaled model.
        trialData.path2ModelFolder = fullfile(clonedFolder,'Model');
        if ~isfolder(trialData.path2ModelFolder)
            mkdir(trialData.path2ModelFolder);
        end

        % Copy geometry
        trialData.path2Geometry = fullfile(trialData.path2ModelFolder,'Geometry');
        copyfile(repo.path2geometry, trialData.path2Geometry);

        % --- Scale in OpenSim API --------------------------------------------

        % Copy model to working directory
        trialData.path2genModel4Scaling = fullfile(trialData.path2ModelFolder, strcat(usedModel,'_locked4Scaling.osim'));
        copyfile(repo.path2genModel, trialData.path2genModel4Scaling);

        % Change generic model in working directory and lock subtalar, MTP for scaling.
        % Load model
        modelFile = trialData.path2genModel4Scaling;

        % Adapt model if selected, e.g. lock subtalar,
        % lockUnlockJoint(modelFile, [], 'subtalar_r', 'lock', 0);
        % lockUnlockJoint(modelFile, [], 'subtalar_l', 'lock', 0);

        % Get start and stop time of static file
        trc = read_trcFile(char(path2Static));
        startTime = trc.Data(10,2);
        stopTime = trc.Data(15,2);  % take only 10 frames at the beginning to speed up the total process.

        % Change xml ScaleSettings file
        xml_file = fullfile(path2setupFolder, scaleTemplate);
        changeXML(xml_file,'mass', char(num2str(trialData.BodyMass)), 1);
        changeXML(xml_file,'model_file', trialData.path2genModel4Scaling, 1); % use the locked model!
        changeXML(xml_file,'marker_set_file', path2markerSet, 1); %marker set
        changeXML(xml_file,'marker_file', path2Static, 2); % 2 -> change twice, also for second node in marker placer
        changeXML(xml_file,'time_range', num2str([startTime stopTime]),2); % 2 -> change twice, also for second node in marker placer

        % Create model name
        trialData.path2scaledModel = erase(strcat(trialData.path2genModel4Scaling(1:end-5),'-scaled.osim'), '_locked4Scaling');

        changeXML(xml_file,'output_model_file',' ' ,1); % keep empty because otherwise I need to unlock the joints as well!
        changeXML(xml_file,'output_model_file', trialData.path2scaledModel, 2, 2); % change second node only

        % Create output files
        scaleFactorFile = fullfile(trialData.path2ModelFolder, strcat(usedModel,'_', dataTag,'_ScaleFactors.xml'));
        motionFile = fullfile(trialData.path2ModelFolder, strcat(usedModel,'_', dataTag, '_Static.mot'));

        changeXML(xml_file,'output_scale_file', scaleFactorFile, 1);
        changeXML(xml_file,'output_motion_file', motionFile, 1);

        % Run OpenSim Scaling in Matlab Window (this ensures that Matlab will proceed only when scaling is finished)

        [~,out] = system(char(strcat(repo.path2opensim ,'\opensim-cmd',{' '}, 'run-tool',{' '}, xml_file)),'-echo');

        % Write Scaling log to text file
        txt = fullfile(trialData.path2ModelFolder, strcat(dataTag, '_ScalingLog.txt'));
        fid = fopen(txt,'wt');
        fprintf(fid, '%s\n%s\n', out);
        fclose(fid);

        % --- Inverse Kinematics ----------------------------------------------
        for i = 1 : length(filesDynamic)

            % Get current file
            current_path2Dynamic = filesDynamic{i};

            % Extract the last part of the path
            [~, current_fileName, ] = fileparts(current_path2Dynamic);

            % Create folder and set path to inverse-kinematics results folder.
            trialData.path2resultsIK = fullfile(clonedFolder,'Kinematics');
            if ~isfolder(trialData.path2resultsIK)
                mkdir(trialData.path2resultsIK);
            end

            % Prepare setUpFile
            xmlFile = fullfile(path2setupFolder, strcat('setup_IK_', dataTag, '_', current_fileName,'.xml'));
            copyfile(fullfile(path2setupFolder, strcat('setup_IK_', dataTag, '.xml')), xmlFile);
            trialData.OpenSimInverseKinematics = xmlFile;

            % Change xml nodes
            changeXML(xmlFile,'model_file', trialData.path2scaledModel, 1);
            changeXML(xmlFile,'results_directory', trialData.path2resultsIK,1);
            changeXML(xmlFile,'marker_file', current_path2Dynamic, 1);
            changeXML(xmlFile,'time_range', [num2str(trialData.startTime),' ', num2str(trialData.stopTime)],1); % Set to whole time spon for now
            changeXML(xmlFile,'output_motion_file', fullfile(trialData.path2resultsIK, strcat(current_fileName,'_', dataTag, '_IK_motion_file.mot')),1);
            changeXML(xmlFile,'report_errors','true',1);
            changeXML(xmlFile,'report_marker_locations','true',1);

            % Write *.bat file and execute it
            % Set environment
            strPaths = 'REM Let Windows know where the opensim libraries are';
            p1 = strcat('set OPENSIM=', repo.path2opensim);
            p2 = '';

            % Run Inverse Kinematics
            str_IK = 'REM Inverse Kinematics - Open Sim';
            IK1 = (['%OPENSIM%\opensim-cmd', ' ', 'run-tool',' ', trialData.OpenSimInverseKinematics]);
            IK2 = ('');
            IK3 = ('');

            % End Bat file
            line_end = 'exit'; % this makes sure that cmd windows closes when finished

            % Write bat file to subject folder
            batFilePart = strcat('start-Simulation');
            batFilePath = fullfile(trialData.path2resultsIK, strcat(batFilePart, '_', current_fileName,'.bat'));
            fid = fopen(batFilePath,'wt');
            fprintf(fid, '%s\n%s\n%s\n\n%s\n%s\n%s\n%s\n\n%s\n', ...
                strPaths,p1, p2, ...
                str_IK, IK1, IK2, IK3, ...
                line_end);
            fclose(fid);

            % Execute *.bat file in cmd
            eval(strcat('!', batFilePath,' &'));  % '&' give the command back to matlab and run next cmd window
        end
    end
    %%
end

%% Final message.
disp('Processing finished ...')



