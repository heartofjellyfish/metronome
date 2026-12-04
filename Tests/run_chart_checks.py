#!/usr/bin/env python3
"""Run chart logic and actual SavedPreset declaration compatibility without SwiftUI."""
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parent.parent
with tempfile.TemporaryDirectory(prefix='chart-checks-') as temporary:
    temp = Path(temporary)
    def check(sources, name):
        exe = str(temp / name)
        subprocess.run(['xcrun', 'swiftc', '-module-cache-path', str(temp / 'cache'), *map(str, sources), '-o', exe], cwd=root, check=True)
        subprocess.run([exe], check=True)
    check(['TheMetronome/L10n.swift', 'TheMetronome/Clock.swift', 'TheMetronome/SongChart.swift', 'TheMetronome/SongChartPlayback.swift', 'Tests/SongChartMain.swift'], 'logic')
    source = (root / 'TheMetronome/MetronomeModel.swift').read_text()
    start = source.index('struct SavedPreset:')
    end = source.index('\nstruct SongSetlist:', start)
    declaration = temp / 'SavedPreset.swift'
    declaration.write_text('import Foundation\n' + source[start:end])
    check(['TheMetronome/L10n.swift', 'TheMetronome/Clock.swift', 'TheMetronome/SongChart.swift', declaration, 'TheMetronome/SongShareFile.swift', 'Tests/ChartCompatibility.swift'], 'compatibility')
