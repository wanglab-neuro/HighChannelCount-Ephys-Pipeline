classdef EphysFun
    methods(Static)
        %% Order and remap traces
        function traces=OrderTraces(traces,numElectrodes,recDuration,channelMap)
            try
                traces=reshape(traces,[numElectrodes recDuration]);
            catch
                traces=reshape(traces',[recDuration numElectrodes]);
            end
            % remap traces
            traces=traces(channelMap,:);
        end

        %% Filter traces
        function traces=FilterTraces(traces,samplingRate,preprocOption)
            if nargin<2; samplingRate=30000; end
            if nargin<3; preprocOption={'CAR','all'}; end
            traces=PreProcData(traces,samplingRate,preprocOption);
        end

        %% FindBestUnits
        function bestUnits=FindBestUnits(unitIDs,pctThreshold)
            if nargin<2
                pctThreshold=5; %default 5% threshold
            end
            unitIDs=double(unitIDs);
            % find most frequent units
            [unitFreq,uniqueUnitIDs]=hist(unitIDs,unique(unitIDs));
            keepUnits=uniqueUnitIDs>0;uniqueUnitIDs=uniqueUnitIDs(keepUnits);
            [unitFreq,freqIdx]=sort(unitFreq(keepUnits),'descend');
            uniqueUnitIDs=uniqueUnitIDs(freqIdx);
            unitFreq=unitFreq./sum(unitFreq)*100;
            bestUnitsIdx=unitFreq>pctThreshold;
            bestUnits=uniqueUnitIDs(bestUnitsIdx); bestUnits=sort(bestUnits);
        end

        %% KeepBestUnits
        function [spikes,recordingTraces,keepTraces]=KeepBestUnits(bestUnits,spikes,allTraces)
            if isfield(spikes,'preferredElectrode')
                try
                    titularChannels = unique(spikes.preferredElectrode(ismember(spikes.unitID,bestUnits)));
                catch
                    titularChannels =find(~cellfun('isempty',spikes.preferredElectrode));
                end
            end
            keepTraces=titularChannels;
            %% Keep selected recording trace and spike times,
            recordingTraces=allTraces(keepTraces,:); %select the trace to keep
            try
                keepUnitsIdx=ismember(spikes.preferredElectrode,keepTraces);
                spikes.unitID=spikes.unitID(keepUnitsIdx);
                spikes.preferredElectrode=spikes.preferredElectrode(keepUnitsIdx);
                try
                    spikes.waveforms=spikes.waveforms(keepUnitsIdx,:);
                catch
                    spikes.waveforms=[];
                end
                spikes.times=spikes.times(keepUnitsIdx);
            catch
            end
        end

        %% MakeRasters
        function [spikeRasters,unitList]=MakeRasters(spikeTimes,unitID,timeUnit,traceLength)
            %% Bin spike counts in 1ms bins
            binSize=1;
            if nargin<2; unitID=ones(1,numel(spikeTimes)); end
            if nargin<3; timeUnit=30000; end
            if nargin<4; traceLength=int32(double(max(spikeTimes))/timeUnit*1000); end
            unitList=unique(unitID); unitList=unitList(unitList>0);
            numUnit=numel(unitList);
            spikeRasters=zeros(numUnit,ceil(traceLength));
            for unitNum=1:numUnit
                unitIdx=unitID==unitList(unitNum);
                if contains(class(spikeTimes),'single')
                    lengthUnitTimeArray=ceil(spikeTimes(find(unitIdx,1,'last'))/single(timeUnit/1000));
                elseif contains(class(spikeTimes),'int32')
                    lengthUnitTimeArray=ceil(spikeTimes(find(unitIdx,1,'last'))/int32(timeUnit/1000));
                elseif contains(class(spikeTimes),'uint64')
                    lengthUnitTimeArray=ceil(spikeTimes(find(unitIdx,1,'last'))/uint64(timeUnit/1000));
                end
                rasters=EphysFun.DownSampleToMilliseconds(...
                    spikeTimes(unitIdx),binSize,timeUnit);
                spikeRasters(unitNum,1:numel(rasters))=rasters;
            end
        end

        %% DownSampleToMilliseconds
        function binnedSpikeTime=DownSampleToMilliseconds(spikeTimeArray,binSize,samplingRate)
            numBin=ceil(max(spikeTimeArray)/(samplingRate/1000)/binSize);
            binEdges=linspace(0,double(max(spikeTimeArray)),numBin+1);
            binnedSpikeTime = histcounts(double(spikeTimeArray), binEdges);
            binnedSpikeTime(binnedSpikeTime>1)=1;
        end

        %% AlignRasters
        function alignedRasters=AlignRasters(binnedSpikes,eventTimes,preAlignWindow,postAlignWindow,SRratio)
            %% create event aligned rasters
            if nargin==2 %define time window limits
                preAlignWindow=100; postAlignWindow=400;
            end
            if nargin<5; SRratio=1; end %default in milliseconds;
            eventTimes=int32(eventTimes*SRratio);
            preAlignWindow=int32(preAlignWindow*SRratio);
            postAlignWindow=int32(postAlignWindow*SRratio);
            alignedRasters=cell(size(binnedSpikes,1),1);
            for cellNum=1:size(binnedSpikes,1)
                cellRasters=nan(numel(eventTimes),preAlignWindow+postAlignWindow);
                for trialNum=1:numel(eventTimes)
                    try
                        cellRasters(trialNum,:)=binnedSpikes(cellNum,...
                            int32(eventTimes(trialNum)-preAlignWindow:...
                            eventTimes(trialNum)+postAlignWindow-1));
                    catch
                        continue
                    end
                end
                alignedRasters{cellNum}=cellRasters(~isnan(sum(cellRasters,2)),:);
            end
            if size(binnedSpikes,1)==1
                alignedRasters=alignedRasters{:};
            end
        end

        %% MakeSDF
        function SDFs_ms=MakeSDF(spikeRasters,sigma)
            %% Compute sdfs
            if nargin<2;sigma=5;end
            SDFs_ms=nan(size(spikeRasters));
            for clusterNum=1:size(SDFs_ms,1)
                SDFs_ms(clusterNum,:)=EphysFun.GaussConv...
                    (spikeRasters(clusterNum,:),sigma)*1000;
            end
        end

        %% GaussConv
        function convTrace=GaussConv(data,sigma,causal)
            %% Convolve trace with gaussian kernel
            if nargin<2;sigma=5;end
            if nargin<3;causal=false;end
            size = 6*sigma;
            width = linspace(-size / 2, size / 2, size);
            gaussFilter = exp(-width .^ 2 / (2 * sigma ^ 2));
            gaussFilter = gaussFilter / sum (gaussFilter); % normalize
            if causal; gaussFilter(x<0)=0; end % causal kernel
            convTrace = conv(data, gaussFilter, 'same');
        end

        %% FindRasterIndices
        function [rasterYInd_ms, rasterXInd_ms]=FindRasterIndices(spikeRasters,unitNum)
            %% Compute raster indices
            [rasterYInd_ms, rasterXInd_ms]=deal(cell(length(unitNum),1));
            for clusterNum=1:length(unitNum)
                [rasterYInd_ms{clusterNum}, rasterXInd_ms{clusterNum}] =...
                    ind2sub(size(spikeRasters(clusterNum,:)),find(spikeRasters(clusterNum,:)));
            end
        end

        %% PlotRaster
        function PlotRaster(spikeRasters,timeStamps,plotType,plotShift,plotCmap)
            if nargin<5 || isempty(plotCmap); plotCmap='k'; end
            if nargin<4 || isempty(plotShift); plotShift = 0; end
            if nargin<3 || isempty(plotType); plotType='diamonds'; end
            if nargin<2 || isempty(timeStamps); timeStamps=1:size(spikeRasters,2); end
            switch plotType
                case 'lines'
                    if size(spikeRasters,1)==1; spikeRasters=repmat(spikeRasters,2,1); end
                    [indy, indx] = ind2sub(size(spikeRasters),find(spikeRasters));
                    indx=timeStamps(indx);
                    indy=indy+plotShift;
                    if size(indx,2) > size(indx,1); indx=permute(indx,[2 1]); indy=permute(indy,[2 1]); end
                    rs_indx=reshape([indx';indx';nan(size(indx'))],1,numel(indx)*3);
                    rs_indy=reshape([indy'-1;indy';nan(size(indy'))],1,numel(indx)*3);
                    line(rs_indx,rs_indy,'color',plotCmap,'LineWidth',1.2);
                case 'bars' %(deprecated - too heavy on memory)
                    [indy, indx] = ind2sub(size(spikeRasters),find(spikeRasters));
                    plot([indx';indx'],[indy'-1;indy']+plotShift,'color',plotCmap,'LineStyle','-');
                case 'diamonds'
                    plot(gca,find(spikeRasters),...
                        ones(1,numel(find(spikeRasters)))*...
                        plotShift,'LineStyle','none',...
                        'Marker','d','MarkerEdgeColor','none',...
                        'MarkerFaceColor',plotCmap,'MarkerSize',4);
                case 'image'
                    imagesc(gca,0,plotShift,spikeRasters);
                    colormap(gca,plotCmap);
                case 'stems'
                    rastH=stem(gca,find(spikeRasters),ones(1,numel(find(spikeRasters)))*plotShift,...
                        'BaseValue',plotShift-1,'Color', plotCmap,'Marker','none');
                    rastBaseH=rastH.BaseLine; rastBaseH.Visible = 'off';
            end
        end

        %% PlotACG
        function PlotACG(unitsIDs,spikeTimes,selectedUnits,samplingRate,axesH,cmap)
            if nargin<5; figure; axesH=gca; end
            if ~exist('cmap','var'); cmap=parula; end
            axes(axesH); hold on; cla(axesH,'reset'); set(axesH,'Visible','on');
            binSize=1/2;
            for unitNum=numel(selectedUnits)
                unitST=spikeTimes(unitsIDs==selectedUnits(unitNum));
                unitST=int32(unitST/(samplingRate/1000*binSize));

                %% bin spikes
                spikeTimeIdx=zeros(1,unitST(end));
                spikeTimeIdx(unitST)=1;
                numBin=ceil(size(spikeTimeIdx,2)/binSize);
                binUnits = histcounts(double(unitST), linspace(0,size(spikeTimeIdx,2),numBin));
                binUnits(binUnits>1)=1; %no more than 1 spike per bin

                %% compute autocorrelogram
                [ACG,lags]=xcorr(double(binUnits),200,'unbiased');
                ACG(lags==0)=0;
                ACGh=bar(lags,ACG,'BarWidth', 1.6);
                ACGh.FaceColor = cmap(selectedUnits,:);
                ACGh.EdgeColor = cmap(selectedUnits,:);
            end
            box off; grid('on');
            xlabel('Autocorrelogram (ms )');
            set(gca,'xlim',[-25 25]/binSize,...
                'xtick',-25/binSize:10:25/binSize,'xticklabel',-25:10*binSize:25,...
                'Color','white','FontSize',10,'FontName','Calibri','TickDir','out');
            hold off
        end

        %% PLotISI
        function PLotISI(unitsIDs,spikeTimes,selectedUnits,samplingRate,axesH,cmap)
            if nargin<5; figure; axesH=gca; end
            if ~exist('cmap','var'); cmap=parula; end
            axes(axesH); hold on; cla(axesH,'reset'); set(axesH,'Visible','on');
            for unitNum=numel(selectedUnits)
                unitST=spikeTimes(unitsIDs==selectedUnits);
                if ~isempty(diff(unitST))
                    ISI=diff(unitST)/(samplingRate/1000);
                    ISIhist=histogram(double(ISI),logspace(0, 4, 50),'LineWidth',1.5);
                    ISIhist.FaceColor = cmap(selectedUnits,:);
                    ISIhist.EdgeColor = cmap(selectedUnits,:);
                end
                xlabel('Interspike Interval (ms)');
                box off; grid('on'); set(gca,'xscale','log','GridAlpha',0.25,'MinorGridAlpha',1);
                set(gca,'xlim',[0 10^4],...
                    'TickDir','out','Color','white','FontSize',10,'FontName','Calibri');
                hold off
            end
        end
    end
end
