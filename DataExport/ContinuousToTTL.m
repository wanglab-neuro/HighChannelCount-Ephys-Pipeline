function [TTLtimes,TTLdur] = ContinuousToTTL(continuousTrace,samplingRate,option)

    [TTLtimes,TTLdur] = deal(cell(size(continuousTrace,1),1));
    for traceNum = 1:size(continuousTrace,1)
        %Set threshold high enough to be above any bleedthrough from other analog channels
        threshold = rms(continuousTrace(traceNum,:)) * 100;
        TTLs = continuousTrace(traceNum,:) > threshold;
        TTLsProperties = regionprops(TTLs, 'Area', 'PixelIdxList');

        % Remove artifacts
        % -----------------------------------------------------------------
        % Assume pulses are triggered at regular interval
        if strcmp(option,'regularinterval')
            TTLdiffs = diff(cellfun(@(timeIndex) timeIndex(1), {TTLsProperties.PixelIdxList}));
            pulseFreq = median(TTLdiffs);
            TTLsProperties = TTLsProperties(TTLdiffs > pulseFreq*0.95);

        % Otherwise assume pulses are regular in duration and longer than transient artifacts
        else
            area = [TTLsProperties.Area];
            non_artifact = area > 2;
            TTLsProperties = TTLsProperties(non_artifact);
        end
        TTLtimes{traceNum} = cellfun(@(timeIndex) timeIndex(1), {TTLsProperties.PixelIdxList});
        TTLdur{traceNum} = [TTLsProperties.Area];
    end

    if strcmp(option,'keepfirstonly') || strcmp(option,'regularinterval')
        TTLtimes = TTLtimes{1};
        TTLdur = TTLdur{1};
    end

    % For continuous, regular camera pulses with narrow pulse width,
    % some camera exposures are so narrow (e.g. 60 us) that 30 kHz
    % sampling rate only receives 1-2 high signal samples, possible to omit pulses
    if strcmp(option,'regularinterval')
        % Find putative first pulse in the train
        first_pulse = find(diff(TTLtimes) > pulseFreq*0.95 & diff(TTLtimes) < pulseFreq*1.05, 1, 'first');

        % Find putative last pulse in the train
        last_pulse = find(diff(TTLtimes) > pulseFreq*0.95 & diff(TTLtimes) < pulseFreq*1.05, 1, 'last');

        % Remove artifacts outside the pulse train (if any)
        if last_pulse < numel(TTLtimes)
            TTLtimes = TTLtimes(first_pulse : last_pulse + 1);
            TTLdur = TTLdur(first_pulse : last_pulse + 1);
        end

        % Find missing pulses
        missingPulses = find(diff(TTLtimes) > pulseFreq*1.5);
        cnt = 0;
        for p = 1:numel(missingPulses)
            missingPulses(p) = missingPulses(p) + cnt;
            cnt = cnt + 1;
        end

        % Interpolate missing pulses
        xq = 1:numel(TTLtimes) + numel(missingPulses);
        x = xq;
        x(missingPulses + 1) = [];
        try
            TTLtimes = shiftdim(interp1(x, TTLtimes, xq, 'linear', 0));
        catch
            return
        end
        TTLdur = shiftdim(interp1(x, TTLdur, xq, 'linear', 0));
        TTLdur(missingPulses + 1) = 0;
    end

    if false
        figure(1); clf; hold on
        plot(continuousTrace(1,:));
        threshold = rms(continuousTrace(1,:))*20;
        yline(threshold)
    end

end
