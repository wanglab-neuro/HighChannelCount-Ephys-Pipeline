# High Channel Count Ephys Pipeline

MATLAB pipeline for processing silicon probe electrophysiology data (Blackrock Microsystems acquisition) for the Peri-Head Distance project.
Covers the full workflow from raw data export through spike sorting, Phy curation, and waveform analysis.

## Dependencies

The pipeline requires two external packages that are not bundled here. Add them as git submodules (or clone them manually) into the `SpikeSorting/` directory:

```
git submodule add https://github.com/MouseLand/Kilosort SpikeSorting/Kilosort3
git submodule add https://github.com/kwikteam/npy-matlab SpikeSorting/npy-matlab
```

When cloning this repo, initialize submodules with:

```
git clone --recurse-submodules https://github.com/wanglab-neuro/HighChannelCount-Ephys-Pipeline
```

Or if already cloned:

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
