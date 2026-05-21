function [recInfo,varargout] = LoadData(fName,dName,notes)
nout = max(nargout,1) - 1;
varargout = cell(nout,1);
isRecSession = true;
if ~isempty(notes)
    % check if this is a recording session
    [~,mostCommonIdx] = sort(cellfun(@(bn) sum(ismember(fName,bn)), {notes.Sessions.baseName}),'descend');
    sessionProbe = notes.Sessions(mostCommonIdx(1)).probe;
    if isempty(sessionProbe)
        isRecSession = false; %no ephys recording (e.g., training)
    end
end

% Load ephys + TTL data
try
    [recInfo,recordings,spikes,TTLdata] = LoadEphysData(fName,dName);
    [videoTTL,trialTTL,laserTTL] = deal([]);
    if isfield(TTLdata,'channelType')
        videoTTL = TTLdata(strcmp({TTLdata.channelType},'Camera'));
        trialTTL = TTLdata(strcmp({TTLdata.channelType},'Zaber'));
        laserTTL = TTLdata(strcmp({TTLdata.channelType},'Laser'));
    elseif ~isempty(TTLdata)
        % old format
        laserTTL = TTLdata([TTLdata.samplingRate]==1000);
        laserTTL.channelType = 'Laser';
        laserTTL.timeBase = 's';
    end

    if isempty(recordings)
        isRecSession = false;
    end

    varargout{1} = recordings;
    varargout{2} = spikes;
    varargout{3} = videoTTL;
    varargout{4} = trialTTL;
    varargout{5} = laserTTL;

catch e
    disp(e)
end

if isRecSession
    if ~isfield(recInfo,'chanID')
        chanID = [];
    else
        chanID = recInfo.chanID;
    end
    [recInfo.probeFileName,recInfo.probePathName] = GetProbe(dName,notes,chanID,isRecSession);
end

%% load other data
if contains(fName,{'.nev','.ns'})
    NEVdata = openNEV(fullfile(dName,[fName(1:end-3), 'nev']),'overwrite');
    if isfield(NEVdata.ElectrodesInfo,'ElectrodeLabel')
        fsIdx = cellfun(@(x) contains(x','FlowSensor'),{NEVdata.ElectrodesInfo.ElectrodeLabel});
        if any(fsIdx)
            try
                fsData = openNSx(fullfile(dName,[fName(1:end-3), 'ns4'])); % NS4 files record at 10k samples/second
                fsIdx = cellfun(@(x) contains(x,'FlowSensor'),{fsData.ElectrodesInfo.Label});
                varargout{6} = fsData.Data(fsIdx,:);
            catch
            end
        end
        reIdx = cellfun(@(x) contains(x','RotaryEncoder'),{NEVdata.ElectrodesInfo.ElectrodeLabel});
        if any(reIdx)
            try
                reData = openNSx(fullfile(dName,[fName(1:end-3), 'ns2'])); % NS2 files record at 1k samples/second
                reIdx = cellfun(@(x) contains(x,'RotaryEncoder'),{reData.ElectrodesInfo.Label});
                varargout{7} = reData.Data(reIdx,:);
            catch
            end
        end
    end
end
