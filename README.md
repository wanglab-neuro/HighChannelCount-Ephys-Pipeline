# High Channel Count Ephys Pipeline

MATLAB pipeline for processing silicon probe electrophysiology data (Blackrock Microsystems acquisition) for the [Peri-Head Distance project](https://github.com/wanglab-neuro/2026_Xiao-Severson_Peri-head-distance).  

Based on the [HCCE pipeline](https://github.com/wanglab-neuro/HighChannelCount-Ephys-Pipeline.git). The branch `Wenxi_PHD` is the version of record for the Peri-Head Distance project's paper.
 
Covers the full processing workflow from raw data export through spike sorting, Phy curation, and waveform analysis.

## Dependencies

The pipeline requires two external packages (Kilosort3 and npy-matlab) that are included as git submodules.
When cloning this repo, initialize submodules with:

```
git clone --recurse-submodules https://github.com/wanglab-neuro/HighChannelCount-Ephys-Pipeline
```

Or if the repo is already cloned:

```
git submodule update --init --recursive
```

### Third-party licenses

| Package | License | Source |
|---|---|---|
| [Kilosort3](https://github.com/MouseLand/Kilosort) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Pachitariu et al., [10.5281/zenodo.10713583](https://doi.org/10.5281/zenodo.10713583) |
| [npy-matlab](https://github.com/kwikteam/npy-matlab) | [BSD-2-Clause](https://github.com/kwikteam/npy-matlab/blob/master/LICENSE) | kwikteam |

## Usage

See `HCCE_loop.m` for a batch script template covering the full pipeline:

1. **Ingest** raw Blackrock/Open Ephys data → `HCCE_pipeline(..., exportData=true)`
2. **Sort** spikes with Kilosort3 → `HCCE_pipeline(..., spikeSort=true)`
3. **Curate** clusters in [Phy](https://github.com/cortex-lab/phy): `phy template-gui params.py`
4. **Export** curated spike times → `phy2mat2`
5. **Deduplicate** across shanks → `find_dupe_units_overlap`
6. **Analyze waveforms** → `compute_waveform_stats` / `compile_waveform_stats`

## License

This pipeline is released under the [MIT License](LICENSE). Third-party packages retain their original licenses (see above).
