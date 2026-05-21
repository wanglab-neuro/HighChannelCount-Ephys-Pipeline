import sys
import numpy as np
import os
from phylib.io.model import load_model

file_path = sys.argv[1]
model = load_model(os.path.normpath(os.path.join(file_path, 'params.py')))

cluster_id = int(sys.argv[2])

wv = {'waveforms': []}
wv["waveforms"] = model.get_cluster_spike_waveforms(cluster_id)
wv["mean_waveforms"] = model.get_cluster_mean_waveforms(cluster_id)

cluster_spike_inds = model.get_cluster_spikes(cluster_id)
all_spike_times = model.spike_times
wv["spike_times"] = all_spike_times[cluster_spike_inds]
print("Loaded {} spike times from cluster_id {}...".format(len(wv["spike_times"]), cluster_id))
print("Spike times are of data type {}...".format(all_spike_times.dtype))

n_spikes, n_samples, n_channels_loc = wv["waveforms"].shape
print("Loaded {} spike waveforms from cluster_id {}...".format(n_spikes, cluster_id))
