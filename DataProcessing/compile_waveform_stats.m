function [sst, error_table] = compile_waveform_stats(result_dir, varargin)
    p = inputParser;
    p.addParameter('show_histogram', false);
    p.addParameter('ephys_sampling_rate', 3e4); % Hz
    p.addParameter('label', 'naive');
    p.parse(varargin{:});

    waveform_files = dir(fullfile(result_dir, '*waveforms.mat'));
    for i = numel(waveform_files):-1:1
        try
            fn = fullfile(waveform_files(i).folder, waveform_files(i).name);
            disp(['(' num2str(i) '/' num2str(numel(waveform_files)) ')'])
            disp(waveform_files(i).name)

            unit_id{i,1} = matfile(fn).unit_names;
            max_ch{i,1} = matfile(fn).ch_id;
            mean_waveform{i,1} = matfile(fn).mean_waveform;
            if numel(mean_waveform{i,1})==32
                mean_waveform{i,1} = interp1(1:32, mean_waveform{i,1}, 1:(31/47):32, 'linear');
            end
            snr{i,1} = cell2mat(matfile(fn).snr);
            start_time{i,1} = repmat(matfile(fn).start_time, size(matfile(fn).snr));
            end_time{i,1} = repmat(matfile(fn).end_time, size(matfile(fn).snr));
            pause(0.001)
        catch e
            disp(e)
        end
    end

    uid = cellfun(@(x) string(x), shiftdim(unit_id), 'Uni',0);
    unit_id = [];
    for r = 1:numel(uid)
        unit_id = cat(1, unit_id, uid{r});
    end
    max_ch = cell2mat(max_ch);
    mean_waveform = cell2mat(mean_waveform);
    snr = cell2mat(snr);
    start_time = cell2mat(start_time);
    end_time = cell2mat(end_time);

    sst = table(max_ch, mean_waveform, snr, start_time, end_time, 'RowNames',unit_id);

    disp(['Compiled spike waveform stats for ' num2str(size(sst,1)) ' units'])

    save(fullfile(result_dir, ['spike_stats_table_' p.Results.label]), "sst");

    function error_shade(y, err, varargin)
        ip = inputParser();
        ip.addOptional('x', []);
        ip.addParameter('color', 'k');
        ip.addParameter('alpha', 0.3, @isnumeric);
        ip.parse(varargin{:});
        x = ip.Results.x;

        if isempty(x)
            x = repmat((1 : size(y,1))', 1, size(y,2));
        end

        for ii = 1 : size(x,2)
            patch([ x(:,ii); flip(x(:,ii)) ], [ y(:,ii)+err(:,ii); flip(y(:,ii)-err(:,ii)) ], ip.Results.color, ...
                'FaceAlpha',ip.Results.alpha, ...
                'LineStyle','none');
        end
    end
end
