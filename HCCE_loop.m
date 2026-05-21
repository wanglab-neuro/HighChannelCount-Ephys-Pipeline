% HCCE pipeline batch script
clear; clc

%% Python setup (run once per MATLAB session, requires restart to take effect)
python_exe = '';  % path to python.exe in your MATLAB conda environment
pyenv(Version=python_exe)
py.importlib.import_module('numpy')

%%
clear; clc
base_dir = '';  % root directory containing dated session folders
rec_dirs = {
    % '<date>_<type>\session_N'
};

%% Run ingestion (requires user input for probe map)
for f = 1:numel(rec_dirs)
    clearAllMemoizedCaches
    cd(fullfile(base_dir,rec_dirs{f},'ephys'))
    HCCE_pipeline(cd,0,1,0)
end

%% Run spike sorting (no UI)
close all
for f = 1:numel(rec_dirs)
    clearAllMemoizedCaches
    reset(gpuDevice(1))
    cd(fullfile(base_dir,rec_dirs{f},'ephys'))
    HCCE_pipeline(cd,0,0,1)
end

%% Curate Kilosort clusters in Phy
% cd /d <kilosort folder where params.py is saved>
% phy template-gui params.py

%% Extract spike times from phy output
base_dir = '';  % root directory containing dated session folders
temp_dir = '';  % scratch directory for temporary .dat files
ks_dirs = {
    % '<date>_<type>\session_N\ephys\SpikeSorting\<rec_name>\kilosort2'
};

for k = 1:numel(ks_dirs)
    disp(ks_dirs{k})
    try
        close all
        ks_dir = fullfile(base_dir, ks_dirs{k});
        fp = strsplit(ks_dir, filesep);
        rec_name = fp{end-1};
        rec_dir = [fp{find(contains(fp,'20'),1,'first')} filesep fp{find(contains(fp,'session'),1,'first')}];

        temp_file = fullfile(temp_dir, [rec_name '.dat']);
        found_temp_file = isfile(temp_file);

        try
            delete(temp_file)
        end

        if ~found_temp_file
            clearAllMemoizedCaches
            reset(gpuDevice(1))
            cd(fullfile(base_dir, rec_dir, 'ephys'))
            HCCE_pipeline(cd,0,0,1,0,1)
        end

        T = phy2mat2(ks_dir, 'rec_name',rec_name, 'cluster_group',"good");
        % T = phy2mat2(ks_dir, 'rec_name',rec_name, 'cluster_group',"good+mua");

        if isfile(temp_file)
            delete(temp_file)
        end
    catch e
        disp(e)
    end
end

%% Remove duplicate units
base_dir = '';  % root directory containing dated session folders
ks_dirs = {
    % '<date>_<type>\session_N\ephys'
};

for k = 1:numel(ks_dirs)
    try
        delete(fullfile(base_dir, ks_dirs{k}, 'dupe_units.mat'))
    end
    try
        find_dupe_units_overlap(fullfile(base_dir, ks_dirs{k}));
    catch e
        disp(e.message);
        for i = 1:numel(e.stack)
            disp(['File: ' e.stack(i).file]);
            disp(['Function: ' e.stack(i).name]);
            disp(['Line: ' num2str(e.stack(i).line)]);
            disp(' ');
        end
    end
end

%% Compile waveform stats – naive dataset
base_dir = '';  % root directory containing dated session folders
rec_dirs = {
    % '<date>_<type>\session_N'
};

result_dir = fullfile(base_dir, 'WaveformStats_naive');
if ~isfolder(result_dir); mkdir(result_dir); end
e = compute_waveform_stats(result_dir, fullfile(base_dir, rec_dirs), ...
    'show_waveforms',true, 'pv_threshold',0);
compile_waveform_stats(result_dir, 'show_histogram',true, 'label','naive');

%% Compile waveform stats – one-whisker dataset
base_dir = '';  % root directory containing dated session folders
rec_dirs = {
    % '<date>_<type>\session_N'
};

result_dir = fullfile(base_dir, 'WaveformStats_OneWhisker');
if ~isfolder(result_dir); mkdir(result_dir); end
e = compute_waveform_stats(result_dir, fullfile(base_dir, rec_dirs), 'show_waveforms',true, 'pv_threshold',0);
compile_waveform_stats(result_dir, 'show_histogram',true, 'label','cut');

%% Compile waveform stats – tungsten electrode dataset
base_dir = '';  % root directory containing dated session folders
rec_dirs = {
    % '<date>_<type>/session_N'
};

result_dir = fullfile(base_dir, 'WaveformStats_Tungsten');
if ~isfolder(result_dir); mkdir(result_dir); end
e = compute_waveform_stats(result_dir, fullfile(base_dir, rec_dirs), 'show_waveforms',true, 'pv_threshold',0);
compile_waveform_stats(result_dir, 'show_histogram',true, 'label','tungsten');

%% Analyze waveforms
% Run analyze_waveform_stats to identify units passing spike sorting
% quality metrics and append 'acceptable' column to sst table.

%% Manually merge duplicate units after waveform inspection
% base_dir = '';
% rec_dir = '<date>_<type>\session_N\ephys';
% units2merge = {[12,13], [17,18], [24,25], [26,27]};
% merge_units_manual(fullfile(base_dir,rec_dir), units2merge)
