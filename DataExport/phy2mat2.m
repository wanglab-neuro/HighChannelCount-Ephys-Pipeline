function [T,e] = phy2mat2(rec_dir,varargin)

    p = inputParser;
    p.addParameter('rec_name', 'date_mouse')
    p.addParameter('num_channels', 32);
    p.addParameter('waveform_samples', 21:68);
    p.addParameter('show_waveforms', false);
    p.addParameter('cluster_group', "good")
    p.parse(varargin{:});

    ks_dir = fullfile(rec_dir);
    result_dir = fullfile(rec_dir);
    if ~isfolder(result_dir); mkdir(result_dir); end

    show_waveforms = p.Results.show_waveforms;
    waveform_samples = p.Results.waveform_samples;
    num_channels = p.Results.num_channels;
    rec_name = p.Results.rec_name;

    clusters = tdfread(fullfile(ks_dir, 'cluster_group.tsv'));
    if strcmp(p.Results.cluster_group, "good")
        cluster_ids = clusters.cluster_id(strcmp(clusters.group,"good"));
    elseif strcmp(p.Results.cluster_group, "good+mua")
        cluster_ids = clusters.cluster_id(strcmp(clusters.group,"good") | strcmp(clusters.group, "mua"));
    elseif strcmp(p.Results.cluster_group, "mua")
        cluster_ids = clusters.cluster_id(strcmp(clusters.group, "mua"));
    end
    clust_num = numel(cluster_ids);

    [time_array, cluster_array, waveform_array, ...
        waveform_std, waveform_noise, channel_id_array, top_channel] = deal(cell(clust_num, 1));

    for c = 1:clust_num
        try
            disp(['(' num2str(c) '/' num2str(clust_num) ')'])
            cmd{1} = fullfile(fileparts(mfilename('fullpath')), 'extractWaveforms.py');
            cmd{2} = ks_dir;
            cmd{3} = num2str(cluster_ids(c));
            wv = struct(pyrunfile(strjoin(cmd),"wv"));
            pause(0.05)

            spike_times = double(wv.spike_times);
            channel_ids = int16(wv.mean_waveforms.channel_ids);
            wv = double(wv.waveforms)*0.195 / 1000; % int16 to mV
            mean_waveforms = mean(wv,1);
            std_waveforms = squeeze(std(wv,[],1));

            % Noise = std of mean-subtracted waveforms (residual variability per channel)
            wv_mean_sub = wv - mean_waveforms;
            wv_mean_sub = wv_mean_sub(:,waveform_samples,:);
            wv_mean_sub = reshape(wv_mean_sub,[size(wv_mean_sub,1)*size(wv_mean_sub,2), size(wv_mean_sub,3)]);
            noise_waveforms = squeeze(std(wv_mean_sub,[],1));
            mean_waveforms = squeeze(mean_waveforms);

            if show_waveforms
                tiledlayout('flow', 'Padding','none', 'TileSpacing','compact');
                figure(1); clf
                set(gcf,'Color','w')
                yl = [min(min(mean_waveforms)) max(max(mean_waveforms))];
                for i = 1:size(mean_waveforms,2)
                    nexttile
                    plot(mean_waveforms(:,i), 'LineWidth',2)
                    axis square tight off
                    set(gca, 'TickDir','out', 'box','off', ...
                        'XColor','none', 'XTick',[], 'YTick',[])
                    ylim(yl)
                    text(10,2*yl(2)/3,num2str(channel_ids(i)))
                end
                pause(0.05)
            end

            tmp_mean = mean_waveforms(waveform_samples, :);
            sum_abs = sum(abs(tmp_mean));
            channel_list = zeros(1, num_channels);
            for i = 0:num_channels-1
                ind = find(channel_ids == i);
                if ind
                    channel_list((fix(i+1))) = channel_list((fix(i+1))) + sum_abs(ind);
                end
            end
            [~,max_ind] = max(sum_abs);

            time_array{c} = spike_times';
            cluster_array{c} = cluster_ids(c);
            waveform_array{c} = mean_waveforms(waveform_samples,:);
            waveform_std{c} = std_waveforms(waveform_samples,:);
            waveform_noise{c} = noise_waveforms;
            channel_id_array{c} = channel_ids;
            top_channel{c} = channel_ids(max_ind);
        catch e
            disp(e)
        end
    end

    fp = strsplit(ks_dir, filesep);
    out_dir = strjoin(fp(1:end-3), filesep);
    T = cellfun(@(st,cl,id,mw,sw,nw,t) struct(...
        'spike_times',st, ...
        'cluster_id',cl, ...
        'channel_ids',id, ...
        'mean_waveform',mw, ...
        'std_waveform',sw, ...
        'noise_waveform',nw, ...
        'top_channel',t), ...
        time_array, ...
        cluster_array, ...
        channel_id_array, ...
        waveform_array, ...
        waveform_std, ...
        waveform_noise, ...
        top_channel, ...
        'Uni',0);

    if ~isempty(T)
        save(fullfile(out_dir, ['spikeWaveforms_' rec_name '.mat']), 'T');
    end
    disp('Done extracting waveforms from phy!')

end
