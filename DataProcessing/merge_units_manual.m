function p = merge_units_manual(rec_dir, units2merge)
    % Merge units in cell array units2merge

    spikes_file = dir(fullfile(rec_dir,'spike_times.mat'));
    spike_times = matfile(fullfile(rec_dir,spikes_file(1).name)).spike_times;

    [~,merge_order] = sort(cellfun(@(x) max(x), units2merge, 'Uni',1), 'descend');
    units2merge = units2merge(merge_order);
    units2remove = [];
    cnt = 1;

    for i = 1:numel(units2merge)
        [~,min_unit] = min(units2merge{i});
        for n = 2:numel(units2merge{i})
            spike_times{units2merge{i}(min_unit)} = cat(1, ...
                spike_times{units2merge{i}(min_unit)}, ...
                spike_times{units2merge{i}(n)});
        end

        spike_times{units2merge{i}(min_unit)} = sort(spike_times{units2merge{i}(min_unit)}, 'ascend');

        isi = diff(spike_times{units2merge{i}(min_unit)});
        dist = histcounts(isi,linspace(0,1e-1,101));
        figure(cnt); clf
        set(gcf, 'Color','w')
        bar(dist, 'FaceColor','k', 'EdgeColor','k')
        set(gca, 'TickDir','out')
        pause(0.001)

        for n = 2:numel(units2merge{i})
            units2remove = [units2remove units2merge{i}(n)];
        end
        cnt = cnt + 1;
    end

    spike_times(units2remove) = [];
    save(fullfile(rec_dir, spikes_file(1).name), 'spike_times')

end
