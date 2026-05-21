function rez = RunKS_GetTempOnly(configFileName)
% see original file master_kilosort.m
% Runs only the preprocessing step to generate temp_wh.dat, without full sorting.

%% parameters
% run generated config file to create ops (see GenerateKSConfigFile)
run(configFileName);
dataDir = ops.exportDir; % the raw data binary file is in this folder
tempDir = ops.tempDir; % path to temporary binary file (same size as data, should be on fast SSD)
if ~isfield(ops,'fproc')
    ops.fproc   = fullfile(tempDir, 'temp_wh.dat'); % proc file on a fast SSD
end
chanMapFile = ops.chanMap;
ops.chanMap = chanMapFile;

% main parameter changes from Kilosort2 to v2.5
ops.sig        = 20;  % spatial smoothness constant for registration
ops.fshigh     = 300; % high-pass more aggresively
ops.nblocks    = 1; % blocks for registration. 0 turns it off, 1 does rigid registration.

% main parameter changes from Kilosort2.5 to v3.0
ops.Th       = [9 9];

% is there a channel map file in this folder?
fs = dir(fullfile(dataDir, '*chan*.mat'));
if ~isempty(fs)
    ops.chanMap = fullfile(dataDir, fs(1).name);
end

if ~isfield(ops,'NchanTOT')
    ops.NchanTOT = numel(load(ops.chanMap,'chanMap')); % total number of channels in your recording
end

if ~isfield(ops,'trange')
    ops.trange = [0 Inf]; % time range to sort
end

% find the binary file
if ~isfield(ops,'fbinary')
    fprintf('Looking for data inside %s \n', dataDir)
    fs          = [dir(fullfile(dataDir, '*.bin')) dir(fullfile(dataDir, '*.dat'))];
    ops.fbinary = fullfile(dataDir, fs(1).name);
end

%% run KiloSort (2.5) - preprocessing only
rez = preprocessDataSub(ops); % preprocess data and extract spikes for initialization

%% Save results file
rez.cProj = [];
rez.cProjPC = [];

[~, isort]   = sortrows(rez.st3);
rez.st3      = rez.st3(isort, :);

rez_fields = fieldnames(rez);
for i = 1:numel(rez_fields)
    field_name = rez_fields{i};
    if(isa(rez.(field_name), 'gpuArray'))
        rez.(field_name) = gather(rez.(field_name));
    end
end

fprintf('Saving final results in rez2  \n')
fname = fullfile(dataDir, 'rez2.mat');
save(fname, 'rez', '-v7.3');
