function [data,rec,spikes,TTLs] = LoadEphys_Blackrock(dName,fName,fillMissing)

%% Blackrock data. File extension depends on sampling rate
%         500 S/s: Records at 500 samples/second. Saved as NS1 file.
%         1 kS/s: Records at 1k samples/second. Saved as NS2 file.
%         2 kS/s: Records at 2k samples/second. Saved as NS3 file.
%         10 kS/s: Records at 10k samples/second. Saved as NS4 file. e.g., TTLs
%         30 kS/s: Records at 30k samples/second. Saved as NS5 file.
%         Raw: Records the raw data at 30k samples/second. Saved as NS6 file.

if nargin < 3
    fillMissing = true;
end

wb = waitbar( 0, 'Reading Data File...' );
tic
data = openNSx(fullfile(dName,fName));

if iscell(data.Data) && size(data.Data,2) > 1 % gets split into two cells sometimes for no reason
    data.Data = [data.Data{:}];
end

spikes = struct('clusters',[], 'electrodes',[], 'spikeTimes',[], 'waveForms',[], 'metadata',[]);

% Get channel info and spike data
eventData = openNEV(fullfile(dName,[fName(1:end-3) 'nev']),'overwrite','nomat');
spikes.clusters = eventData.Data.Spikes.Unit;
spikes.electrodes = eventData.Data.Spikes.Electrode;
spikes.spikeTimes = eventData.Data.Spikes.TimeStamp;
spikes.waveForms = eventData.Data.Spikes.Waveform;

if ~isfield(data,'ElectrodesInfo') %depend on file format version
    data = CatStruct(data, rmfield(eventData,{'Data','MetaTags'}));
end
% get basic info about recording
rec.dirName = dName;
rec.fileName = fName;
rec.duration_sec = data.MetaTags.DataDurationSec;
rec.dataPoints = data.MetaTags.DataPoints;
rec.samplingRate = data.MetaTags.SamplingFreq;
rec.bitResolution = 0.25; % +/-8 mV @ 16-Bit => 16000/2^16 = 0.2441 uV
rec.chanID = data.MetaTags.ChannelID;
[~,rec.chanList] = sort(rec.chanID);
[~,rec.chanList] = sort(rec.chanList);
if ~isfield(data.ElectrodesInfo,'Label') || ...
        (isfield(data.ElectrodesInfo,'Label') && ...
        ~sum(cellfun(@(x) contains(x,'ainp1'),{data.ElectrodesInfo.Label})))
    % maybe no Analog channels were recorded but caution: they may be
    % labeled as any digital channel. Check Connector banks
    analogChannels = cellfun(@(x) contains(x,'D'),{data.ElectrodesInfo.ConnectorBank});
    rec.chanID = rec.chanID(ismember(rec.chanList,find(~analogChannels)));
    if isempty(rec.chanID)
        % check whether recording was actually done with the analog channel
        analogChIdx = contains(data.ElectrodesInfo.Label,{'Dam80'});
        data.Data = data.Data(analogChIdx,:);
    else
        data.Data = data.Data(ismember(rec.chanList,find(~analogChannels)),:);
    end
end
rec.numRecChan = size(data.Data,1);
rec.date = data.MetaTags.DateTime;
rec.start_time = datevec(data.MetaTags.DateTime);
if ~isempty(data.MetaTags.DateTimeRaw)
    rec.start_time = [rec.start_time(4:6),data.MetaTags.DateTimeRaw(end)];
else
    rec.start_time = [rec.start_time(4:6)];
end

% keep only raw data in data variable
data = data.Data;

channelNumValues = int16([16, 32, 64, 128]);
chanDiff = channelNumValues - int16(max(rec.chanID));
expectedChanNum = uint16(channelNumValues(chanDiff == min(abs(chanDiff))));

if rec.numRecChan < expectedChanNum && fillMissing
    % Find missing channels and add as null data
    expandedData = zeros(expectedChanNum,size(data,2),'int16');
    expandedData(rec.chanID,:) = data;
    data = expandedData;
    clearvars expandedData
    rec.chanID = 1:expectedChanNum;
    [~,rec.chanList] = sort(rec.chanID);
    rec.numRecChan = expectedChanNum;
end

disp(['took ' num2str(toc) ' seconds to load data']);
rec.sys = 'Blackrock';

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% get TTL times and structure
waitbar( 0.5, wb, 'getting TTL times and structure');
TTLs = struct('channelType',[], 'timeBase',[], 'start',[], 'end',[], 'interval',[], ...
    'TTLtimes',[], 'samplingRate',[], 'continuous',[]);

samplingRate = double(eventData.MetaTags.SampleRes);
digInEvents = eventData.Data.SerialDigitalIO.UnparsedData;
digInTimes = double(eventData.Data.SerialDigitalIO.TimeStamp);

%% find TTL detection type: rising only, or rising + falling
if mode(diff(digInTimes)) > (samplingRate / 1000) % TTL timestamp < 1 ms
    TTLtype = 'rise';
else
    TTLtype = 'rise&fall';
end

%% Load Digital TTLs
TTL_ID = logical(fliplr(dec2bin(digInEvents) - '0'));
if ~isempty(TTL_ID)
    TTLs = rmfield(TTLs,'continuous');
    channelIDs = strsplit(deblank(eventData.IOLabels{1, 2}),'_');
    if size(TTL_ID,2) > size(channelIDs,2)
        labelDict = {'CZ'};
        labelMatchIdx = cellfun(@(x) contains(channelIDs,x), labelDict);
        if any(labelMatchIdx)
            switch labelDict{labelMatchIdx}
                case 'CZ'
                    channelIDs{1} = 'Camera';
                    channelIDs{2} = 'Zaber';
                    TTL_ID(:,3:end) = [];
                otherwise
            end
        else
            for digCh = size(channelIDs,2) + (1:size(TTL_ID,2) - size(channelIDs,2))
                channelIDs{digCh} = ['DIGIN_' num2str(digCh)];
            end
        end
    end
    for TTLChan = size(TTL_ID,2):-1:1
        if any(TTL_ID(:,TTLChan))
            if contains(channelIDs{TTLChan}, 'Camera')
                TTLtype = 'rise';
            elseif strcmp(channelIDs{TTLChan}, 'Zaber')
                TTLtype = 'rise&fall';
            end
            switch TTLtype
                case 'rise'
                    TTLIdx = find(TTL_ID(:,TTLChan));
                    TTLdur = mode(diff(digInTimes(TTLIdx)))/2;
                    TTLdur = max([TTLdur samplingRate/1000]);
                    TTLIdx = TTLIdx(~ismember(TTLIdx, find(diff(digInTimes(TTLIdx))<TTLdur)+1));
                case 'rise&fall'
                    TTLIdx = bwconncomp(TTL_ID(:,TTLChan));
                    if TTLIdx.NumObjects==1
                        disp('Only one TTL channel. Check results, this bit of code in LoadEphys_Blackrock hasnt been tested');
                        keyboard;
                    end
                    TTLIdx_fall = bwconncomp(~TTL_ID(:,TTLChan));
                    if numel(TTLIdx_fall.PixelIdxList) > numel(TTLIdx.PixelIdxList)
                        TTLIdx_fall.PixelIdxList = TTLIdx_fall.PixelIdxList(1:end-1);
                    end
                    try
                        TTLdur = cell2mat(cellfun(@(rise,fall) digInTimes(fall) - digInTimes(rise), ...
                            TTLIdx.PixelIdxList, TTLIdx_fall.PixelIdxList, 'Uni',0));
                    catch
                        TTLdur = cell2mat(cellfun(@(rise) numel(rise), TTLIdx.PixelIdxList, 'Uni',0));
                    end
                    TTLIdx = cellfun(@(pulse) pulse(1), TTLIdx.PixelIdxList);
                    if TTLIdx(end)==numel(digInEvents)
                        TTLIdx = TTLIdx(1:end-1);
                        TTLdur = TTLdur(1:end-1);
                    end
                    if TTLIdx(1)==1
                        TTLIdx = TTLIdx(2:end);
                        TTLdur = TTLdur(2:end);
                    end
            end
            try
                chNum = size(TTL_ID,2) - TTLChan + 1;
                TTLs(chNum).channelType = channelIDs{TTLChan};
                TTLs(chNum).start = shiftdim(digInTimes(TTLIdx)) / samplingRate;
                TTLs(chNum).end = shiftdim(digInTimes(TTLIdx) + TTLdur) / samplingRate;
                TTLs(chNum).interval = median(diff(TTLs(chNum).start));
                TTLs(chNum).timeBase = 'sec';
                TTLs(chNum).samplingRate = samplingRate;
                TTLs(chNum).TTLtimes = shiftdim(digInTimes(TTLIdx));
                disp(['Extracted ' num2str(numel(TTLs(chNum).TTLtimes)) ' ' channelIDs{TTLChan} ' TTLs from digital...']);
            catch e
                disp(e)
                continue;
            end
        else
            continue;
        end
    end

elseif contains(fName,'.nev')
    %find which analog channel has inputs
    TTLChannel = cellfun(@(x) contains(x','ain'),{eventData.ElectrodesInfo.ElectrodeLabel}) & ...
        [eventData.ElectrodesInfo.DigitalFactor]>1000 & [eventData.ElectrodesInfo.HighThreshold]>0;
    if sum(TTLChannel)==0 %then assume TTL was AIN 1
        TTLChannel = cellfun(@(x) contains(x','ainp1'),{eventData.ElectrodesInfo.ElectrodeLabel}) & ...
            [eventData.ElectrodesInfo.DigitalFactor]>1000;
    end

    TTLChannel = eventData.ElectrodesInfo(TTLChannel).ElectrodeID;
    TTL_times = eventData.Data.Spikes.TimeStamp(eventData.Data.Spikes.Electrode==TTLChannel);
    TTL_shapes = eventData.Data.Spikes.Waveform(:,eventData.Data.Spikes.Electrode==TTLChannel);
    artifactsIdx = median(TTL_shapes) < mean(median(TTL_shapes)) / 10;
    TTLs.start = TTL_times(~artifactsIdx);
else % check analog channels in NS file
    if contains(fName,filesep)
        analogChannel = openNSx(fName);
    else
        try
            syncfName = strrep(fName,'ns6','ns4'); % ns4: analog channel recorded at 10kHz
            analogChannel = openNSx([cd filesep syncfName]);
        catch
            syncfName = strrep(fName,'ns6','ns2'); % ns2: TTL recorded at 1kHz
            analogChannel = openNSx([cd filesep syncfName]);
        end
    end
    % Analog TTL channels (e.g., camera sync on AIN1, laser on AIN1, trial on AIN2/3)
    TTLchannelIDs = [129, 130, 131];
    if any(ismember([analogChannel.MetaTags.ChannelID], TTLchannelIDs))
        analogChannels = find(ismember([analogChannel.MetaTags.ChannelID], TTLchannelIDs));
    elseif any(cellfun(@(x) contains(x,'D'),{analogChannel.ElectrodesInfo.ConnectorBank}))
        analogChannels = cellfun(@(x) contains(x,'D'),{analogChannel.ElectrodesInfo.ConnectorBank});
    end
    analogTTLTrace = analogChannel.Data(analogChannels,:);
    if ~isempty(analogTTLTrace) && ~iscell(analogTTLTrace)
        clear TTLs;
        for TTLChan = 1:size(analogTTLTrace,1)
            [TTLtimes,TTLdur] = ContinuousToTTL(analogTTLTrace(TTLChan,:),analogChannel.MetaTags.SamplingFreq,'keepfirstonly');
            if ~isempty(TTLtimes)
                TTLs{TTLChan} = ConvTTLtoTrials(TTLtimes,TTLdur,analogChannel.MetaTags.SamplingFreq);
            end
        end
        if size(TTLs,2)==1
            TTLs = TTLs{1};
        end
    end
end
%% Check "backup" TTL recordings on analog channel
buFileName = strrep(fName,'ns6','ns5');
if exist(buFileName,'file')~=0
    buTTLs = openNSx(buFileName);
    if any(contains(extractfield(buTTLs.ElectrodesInfo,'Label'),'camera'))
        camTTL = find(contains(extractfield(buTTLs.ElectrodesInfo,'Label'),'camera'));
        analogTTLTrace = buTTLs.Data;
        [TTLtimes,TTLdur] = ContinuousToTTL(analogTTLTrace(camTTL,:), buTTLs.MetaTags.SamplingFreq, 'regularinterval');
        if ~isempty(TTLtimes)
            try
                buTTLs.TTLs = ConvTTLtoTrials(TTLtimes, TTLdur, buTTLs.MetaTags.SamplingFreq);
            catch e
                disp(e)
                buTTLs.TTLs = [];
            end
        end
        if isfield(buTTLs,'TTLs') && ~isempty(buTTLs.TTLs)
            newRow = size(TTLs,2) + 1;
            TTLs(newRow).channelType = 'Camera';
            TTLs(newRow).start = shiftdim(TTLtimes / samplingRate);
            TTLs(newRow).end = shiftdim((TTLtimes + TTLdur) / samplingRate);
            TTLs(newRow).interval = median(diff(TTLs(newRow).start));
            TTLs(newRow).timeBase = 's';
            TTLs(newRow).samplingRate = buTTLs.MetaTags.SamplingFreq;
            TTLs(newRow).TTLtimes = shiftdim(TTLtimes);
            disp(['Extracted ' num2str(numel(TTLtimes)) ' ' TTLs(newRow).channelType ' TTLs from analog...']);
        end
    end

    if any(contains(extractfield(buTTLs.ElectrodesInfo,'Label'),'zaber'))
        zaberTTL = find(contains(extractfield(buTTLs.ElectrodesInfo,'Label'),'zaber'));
        [TTLtimes,TTLdur] = ContinuousToTTL(buTTLs.Data(zaberTTL,:), buTTLs.MetaTags.SamplingFreq, 'keepfirstonly');
        if ~isempty(TTLtimes)
            try
                buTTLs.TTLs = ConvTTLtoTrials(TTLtimes, TTLdur, buTTLs.MetaTags.SamplingFreq);
            catch e
                disp(e)
                buTTLs.TTLs = [];
            end
        end
        if isfield(buTTLs,'TTLs') && ~isempty(buTTLs.TTLs)
            newRow = size(TTLs,2) + 1;
            TTLs(newRow).channelType = 'Zaber';
            TTLs(newRow).start = shiftdim(TTLtimes / samplingRate);
            TTLs(newRow).end = shiftdim((TTLtimes + TTLdur) / samplingRate);
            TTLs(newRow).interval = median(diff(TTLs(newRow).start));
            TTLs(newRow).timeBase = 's';
            TTLs(newRow).samplingRate = buTTLs.MetaTags.SamplingFreq;
            TTLs(newRow).TTLtimes = shiftdim(TTLtimes);
            disp(['Extracted ' num2str(numel(TTLtimes)) ' ' TTLs(newRow).channelType ' TTLs from analog...']);
        end
    end

    if any(contains(extractfield(buTTLs.ElectrodesInfo,'Label'),'laser'))
        laserTTL = find(contains(extractfield(buTTLs.ElectrodesInfo,'Label'),'laser'));
        [TTLtimes,TTLdur] = ContinuousToTTL(buTTLs.Data(laserTTL,:), buTTLs.MetaTags.SamplingFreq, 'keepfirstonly');
        if ~isempty(TTLtimes)
            try
                buTTLs.TTLs = ConvTTLtoTrials(TTLtimes, TTLdur, buTTLs.MetaTags.SamplingFreq);
            catch e
                disp(e)
                buTTLs.TTLs = [];
            end
        end
        if isfield(buTTLs,'TTLs') && ~isempty(buTTLs.TTLs)
            newRow = size(TTLs,2) + 1;
            TTLs(newRow).channelType = 'Laser';
            TTLs(newRow).start = shiftdim(TTLtimes / samplingRate);
            TTLs(newRow).end = shiftdim((TTLtimes + TTLdur) / samplingRate);
            TTLs(newRow).interval = median(diff(TTLs(newRow).start));
            TTLs(newRow).timeBase = 's';
            TTLs(newRow).samplingRate = buTTLs.MetaTags.SamplingFreq;
            TTLs(newRow).TTLtimes = shiftdim(TTLtimes);
            disp(['Extracted ' num2str(numel(TTLtimes)) ' ' TTLs(newRow).channelType ' TTLs from analog...']);
        end
    end
end

if isfield(TTLs,'channelType')
    if any(cellfun(@isempty,{TTLs.channelType}))
        TTLs = TTLs(~cellfun(@isempty,{TTLs.channelType}));
    end
    [channelTypes,~,channelTypeID] = unique({TTLs.channelType});
    channelTypeCount = hist(channelTypeID,unique(channelTypeID));
    duplicateChannel = channelTypeCount>1;
    if any(duplicateChannel)
        duplicateChannelTypes = channelTypes(duplicateChannel);
        remIdx = cell(numel(duplicateChannelTypes), 1);
        for remChan = 1:numel(duplicateChannelTypes)
           chanTypeToRem = duplicateChannelTypes{remChan};
           chanTypeIndex = find(contains({TTLs.channelType},chanTypeToRem));
           remIdx{remChan} = chanTypeIndex(1:end-1);
        end
        remIdx = [remIdx{:}];
        keepIdx = 1:size(TTLs,2);
        keepIdx = keepIdx(~ismember(keepIdx,remIdx));
        TTLs = TTLs(keepIdx);
    end
end

close(wb);
