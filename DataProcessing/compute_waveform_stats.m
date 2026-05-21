function error_table = compute_waveform_stats(result_dir, recdirs, varargin)
    p = inputParser;
    p.addParameter('show_waveforms', false);
    p.addParameter('ephys_sampling_rate', 3e4); % Hz
    p.addParameter('pv_threshold', 0.25); % ms
    p.parse(varargin{:});

    if ~isfolder(result_dir)
        mkdir(result_dir)
    end

    [errors, error_recs] = deal([]);
    for r = 1:numel(recdirs)
        clearvars -except result_dir recdirs r p errors error_recs
        try
            rec_dir = recdirs{r};
            fileparts = strsplit(rec_dir,filesep);
            rec_id = [fileparts{end-1} '_' fileparts{end}];

            session_file = dir(fullfile(rec_dir, 'session.mat'));
            session_file = fullfile(rec_dir, session_file(1).name);
            waveform_file = dir(fullfile(rec_dir, 'ephys', 'spikeWaveforms*.mat'));

            if isempty(waveform_file) % tungsten / MClust sorting
                waveform_file = dir(fullfile(rec_dir, 'ephys', 'sweepArray*sorted*.mat'));
            end
            waveform_file = fullfile(rec_dir, 'ephys', waveform_file(1).name);

            if isfile(session_file) && isfile(waveform_file)
                session = matfile(session_file).session;
                start_time = session.pass_start_times(1) - 5;
                end_time = session.pass_end_times(end) + 5;

                mf = matfile(waveform_file);
                try
                    T = mf.T;
                catch
                    T = session.sortedSpikeTimes;
                end

                if isa(T,'double')
                    mclust = true;
                    num_units = size(session.sortedSpikeTimes,2);
                    for u = 1:num_units
                        st = session.sortedSpikeTimes(:,u);
                        WV = session.sortedSpikeWaveforms;
                        T = cell(num_units,1);
                        T{u}.channel_ids = u-1;
                        T{u}.mean_waveform = mean(WV)';
                        std_wv = shiftdim(std(WV));
                        if length(std_wv) == 32
                            T{u}.noise_waveform = mean(std_wv([1:5 28:32]));
                        else
                            T{u}.noise_waveform = mean(std_wv([1:5 44:48]));
                        end
                        T{u}.spike_times = st;
                    end
                end

                for u = numel(T):-1:1
                    tt_idx{u,1} = T{u}.channel_ids;
                    mean_waveforms{u,1} = T{u}.mean_waveform;
                    try
                        std_waveforms{u,1} = T{u}.noise_waveform;
                    catch
                        std_waveforms{u,1} = NaN(size(T{u}.mean_waveform));
                    end
                end

                energy = cellfun(@(x) sum(sqrt(sum((x-median(x)).^2,1,'omitnan')),1) ./ sqrt(size(x,1)), mean_waveforms, 'Uni',0);
                [~, max_energy_ind] = cellfun(@(x) max(x), energy, 'Uni',0);

                if mclust
                    max_energy_ind = {1};
                end
                max_wv = cellfun(@(x,ind) x(:,ind), mean_waveforms, max_energy_ind, 'Uni',0);

                mean_waveform = cell2mat(max_wv')';

                [peaks, ~] = cellfun(@(wv,vind) max(wv), max_wv,  'Uni',0);
                [valleys, valley_ind] = cellfun(@(wv) min(wv), max_wv, 'Uni',0);
                [~, pv_duration] = cellfun(@(wv,vind) max(wv(vind:end)), max_wv, valley_ind, 'Uni',0);

                amplitudes = cellfun(@(p,v) abs(v) + abs(p), peaks, valleys, 'Uni',0);
                std_wv = cellfun(@(x,ind) x(:,ind), std_waveforms, max_energy_ind, 'Uni',0);
                snr = cellfun(@(a,sd) a / sd, amplitudes, std_wv, 'Uni',0);

                pv_diff = cellfun(@(p,v) abs(p) - abs(v), peaks, valleys, 'Uni',0);
                pv_diff = shiftdim(cell2mat(pv_diff));
                pv_duration = shiftdim(cell2mat(pv_duration));
                amplitudes = shiftdim(cell2mat(amplitudes));

                % Flip waveform if pv duration is near zero or peak amp > valley
                wv2flip = find(pv_duration <= 1 | pv_diff < 0);
                for i = 1:numel(wv2flip)
                    ii = wv2flip(i);
                    [~, idx] = cellfun(@(wv) min(-wv), max_wv(ii), 'Uni',0);
                    [~, pv] = cellfun(@(wv,vind) max(-wv(vind:end)), max_wv(ii), idx, 'Uni',0);
                    pv_duration(ii) = cell2mat(pv);
                    if pv_duration(ii) > 1
                        max_wv{ii} = -max_wv{ii};
                    end
                end

                pv_duration = shiftdim(pv_duration / p.Results.ephys_sampling_rate * 1000);
                fast_spiking = shiftdim(pv_duration < p.Results.pv_threshold);
                ch_id = cellfun(@(x,ind) x(ind)+1, tt_idx, max_energy_ind, 'Uni',1);

                if p.Results.show_waveforms
                    colors = zeros(numel(pv_duration),3);
                    colors(~fast_spiking,:) = repmat([1 0 0],sum(~fast_spiking),1);
                    colors(fast_spiking,:) = repmat([0 0 1],sum(fast_spiking),1);

                    figure(1); clf
                    set(gcf, 'Color','w', 'Renderer','painters', ...
                        'units','normalized', 'outerposition',[0 0 1 1])
                    tl = tiledlayout('flow');
                    for i = 1:numel(pv_duration)
                        nexttile
                        hold on
                        plot(mean_waveform(i,:), 'LineWidth',2, 'Color',colors(i,:))
                        unit_id = [ 'unit' num2str(i) ' ch' num2str(ch_id(i)) ' SNR=' num2str(snr{i})];
                        title(unit_id)
                        axis square off
                    end
                    title(tl,strrep(rec_id,'_',' '))
                    pause(0.001)
                end

                for u = numel(pv_duration):-1:1
                    unit_names{u,1} = strjoin({rec_id, 'unit', num2str(u)}, '_');
                end

                filename = [rec_id '_waveforms'];
                file_loc = fullfile(result_dir, filename);
                save(file_loc, 'unit_names', 'ch_id', ...
                    'mean_waveform', 'amplitudes', 'snr', 'start_time', 'end_time');
                disp(['WV stats saved in ' file_loc])

                if p.Results.show_waveforms
                    saveas(gcf, file_loc, 'png')
                    disp(['WV figure saved in ' file_loc])
                end
            end
        catch e
            disp(e)
            errors = [errors; e];
            error_recs = [error_recs; {rec_dir}];
        end
    end

    if ~isempty(errors)
        error_table = table(error_recs, errors);
    else
        error_table = [];
    end
end
