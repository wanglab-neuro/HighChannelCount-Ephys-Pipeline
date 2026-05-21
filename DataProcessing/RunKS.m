function rez = RunKS(configFileName)
% see original file master_kilosort.m

%% [optional] add paths
% addpath(genpath('V:\Code\SpikeSorting\Kilosort2')) % path to kilosort folder
% addpath('V:\Code\Tools\npy-matlab') % for converting to Phy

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
ops.nblocks    = 1; % blocks for registration. 0 turns it off, 1 does rigid registration. Replaces "datashift" option.

% main parameter changes from Kilosort2.5 to v3.0
ops.Th       = [9 9];

% is there a channel map file in this folder?
fs = dir(fullfile(dataDir, '*chan*.mat'));
if ~isempty(fs)
    ops.chanMap = fullfile(dataDir, fs(1).name);
end

if ~isfield(ops,'NchanTOT')
% load number of channels from channel map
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

%% run KiloSort (2.5)
% preprocess data to create temp_wh.dat
rez = preprocessDataSub(ops); % preprocess data and extract spikes for initialization

%% KS 2.5
% Data registation
rez = datashift2(rez, 1);

% main tracking and template matching algorithm
rez = learnAndSolve8b(rez, 256);

% OPTIONAL: remove double-counted spikes - solves issue in which individual spikes are assigned to multiple templates.
% See issue 29: https://github.com/MouseLand/Kilosort/issues/29
% rez = remove_ks2_duplicate_spikes(rez);

% final merges
rez = find_merges(rez, 0);

% final splits by SVD
rez = splitAllClusters(rez, 1);

% decide on cutoff
rez = set_cutoff(rez);
% eliminate widely spread waveforms (likely noise)
rez.good = get_good_units(rez);
fprintf('found %d good units \n', sum(rez.good>0))

% Save python results file for Phy
fprintf('Saving results to Phy  \n')
dataDir = fullfile(dataDir, 'kilosort2');
if ~isfolder(dataDir); mkdir(dataDir); end

% write to Phy
fprintf('Saving results to Phy  \n')
rezToPhy(rez, dataDir);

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
