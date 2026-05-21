function p = find_dupe_units_overlap(rec_dir)
    % Remove duplicate units by spike time cross-correlation
    settings.use_gpu = 1;
    settings.bin_width = 5e-4; % 0.5 ms time bins
    settings.p_thresh = 0.2;

    errors = [];
    data_dir = rec_dir;
    try
        % Load spike times
        spikes_file = dir(fullfile(data_dir,'spikeWaveforms*.mat'));
        T = matfile(fullfile(data_dir,spikes_file(1).name)).T;
        if isstruct(T{1})
            for i = 1:numel(T)
                st.spike_times{i} = T{i}.spike_times;
            end
        else
            st.spike_times = T;
        end

        % Identify duplicate units by fraction overlap within time threshold
        max_time = cell2mat(cellfun(@(x) x(end), st.spike_times, 'Uni',0));
        max_time = ceil(max(max_time));

        time_edges(:,1) = single(0 : settings.bin_width : max_time);
        num_units = numel(st.spike_times);
        p = zeros(num_units,'single');
        if settings.use_gpu && num_units > 1
            time_edges = gpuArray(time_edges);
            p = gpuArray(p);
            for u = numel(st.spike_times):-1:1
                spike_counts(:,u) = logical(histcounts(gpuArray(single(st.spike_times{u})), gpuArray(time_edges)));
            end
            for x = num_units:-1:1
                scx = single(spike_counts(:,x));
                for y = num_units:-1:1
                    if y < x
                        scy = single(spike_counts(:,y));
                        [numX, numY] = deal(sum(scx), sum(scy));
                        if numY < numX
                            p(x,y) = sum((scx & scy)) / numY;
                        else
                            p(x,y) = sum((scx & scy)) / numX;
                        end
                    end
                end
            end
            p = abs(gather(p));
        elseif ~settings.use_gpu && num_units > 1
            spike_counts = cell2mat(cellfun(@(x) shiftdim(histcounts(single(x),time_edges)), st.spike_times, 'Uni',0));
            for x = num_units:-1:1
                scx = single(spike_counts(:,x));
                for y = num_units:-1:1
                    if y < x
                        scy = single(spike_counts(:,y));
                        [numX, numY] = deal(sum(scx), sum(scy));
                        if numY < numX
                            p(x,y) = sum((scx & scy)) / numY;
                        else
                            p(x,y) = sum((scx & scy)) / numX;
                        end
                    end
                end
            end
            clear spike_counts time_edges
        end

        figure(2); clf
        set(gcf, 'Color','w')
        imagesc(p);
        caxis(gca, [0 1])
        cb = colorbar;
        title('Spike count overlap')
        set(gca, 'TickDir','out', 'box','off')
        axis tight square
        saveas(gcf,fullfile(data_dir,'dupe_units.png'))
        pause(0.001)

        dupe_units = [];
        [row,col] = find(p > settings.p_thresh);
        if ~isempty(row) && ~isempty(col)
            dupes = cat(2,row,col);
            for i = size(dupes,1):-1:1
                for j = size(dupes,2):-1:1
                    dupe_spikes(i,j) = numel(st.spike_times{dupes(i,j)});
                end
            end
            dupe_fewer_spikes = min(dupe_spikes,[],2,'omitnan');
            dupe_units = unique(dupes(dupe_spikes==dupe_fewer_spikes));

            save(fullfile(data_dir,'dupe_units.mat'),'dupe_units', '-v7.3')
            pause(0.001)
        end

        spike_times = st.spike_times;
        spike_times(dupe_units) = [];
        save(fullfile(data_dir,'spike_times.mat'),'spike_times','-v7.3')
        pause(0.001)

        T = matfile(fullfile(data_dir, spikes_file(1).name)).T;
        T(dupe_units) = [];
        save(fullfile(data_dir, spikes_file(1).name), 'T', '-v7.3')
        pause(0.001)

        disp([data_dir ': ' num2str(numel(dupe_units)) '/' num2str(num_units) ' dupe unit(s) ' num2str(dupe_units')])
    catch e
        disp(e)
        errors = [errors e];
    end

end
