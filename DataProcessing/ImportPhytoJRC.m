function ImportPhytoJRC(dataDir)
if nargin == 0; dataDir = cd; end

currDir = cd;
cd(dataDir);

%% generate probe and meta files.
GenerateProbeMap_JRC;

%% import results into JRC
if ~exist('dataFiles','var'); load('fileInfo.mat'); end
for fileNum = 1:size(dataFiles,1)
    try
        recInfo = allRecInfo{fileNum};
        cd([recInfo.baseName])
        metaFileName = [recInfo.baseName '_export.meta'];
        jrc('bootstrap',metaFileName,'-noconfirm','-advanced')
        prmFileName = [metaFileName(1:end-4),'prm'];
        movefile(prmFileName,'kilosort2');
        jrc('import-ksort',fullfile(cd,'kilosort2'),false);
        cd ..
    catch
        continue
    end
end

cd(currDir);
