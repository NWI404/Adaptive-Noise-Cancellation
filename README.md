# Adaptive Noise Cancellation (ANC) Using MATLAB

An interactive MATLAB project implementing and comparing adaptive noise cancellation algorithms: **LMS, NLMS, Fast-Start NLMS, and RLS**.

The project demonstrates how adaptive filters can reduce unwanted noise from a primary input using a reference noise signal. It includes waveform visualization, performance analysis, algorithm comparison, filter-weight analysis, and parameter tuning.

## Project Overview

Adaptive Noise Cancellation (ANC) is a signal-processing technique used to suppress unwanted noise from a signal.

This project implements an ANC system in MATLAB and provides an interactive interface to explore and compare different adaptive filtering algorithms.

### Implemented Algorithms

| Algorithm | Description |
|---|---|
| LMS | Least Mean Squares adaptive filtering |
| NLMS | Normalized Least Mean Squares |
| Fast-Start NLMS | Modified NLMS approach with faster initial adaptation |
| RLS | Recursive Least Squares adaptive filtering |

### Features

- Interactive MATLAB graphical user interface.
- Selection and comparison of multiple adaptive filtering algorithms.
- Configurable maximum processing duration.
- Original, noisy, and noise-reduced signal visualization.
- Waveform comparison.
- Learning-curve analysis.
- Power Spectral Density (PSD) analysis.
- Spectrogram visualization.
- Adaptive filter-weight visualization.
- Filter-weight misalignment analysis.
- Algorithm performance comparison.
- Automatic parameter tuning curves.
- Decision and report visualization.

## Repository Structure

```text
Adaptive-Noise-Cancellation/
│
├── data/
│   └── (Add your own reference noise audio files)
    └── (Add your own reference audio files)
│
├── docs/
│   ├── ProjectPresentation_ANC.pptx
│   └── ProjectReport_ANC.pdf
│
├── results/
│   ├── Waveform visualizations
│   ├── Signal analysis plots
│   ├── Filter-weight plots
│   ├── Algorithm comparison graphs
│   ├── Auto-tuning curves
│   ├── GUI screenshots
│   ├── Algorithm_Comparison_Table.csv
│   └── Detailed_ANC_Project_Report.txt
│
├── src/
│   └── Adaptive_ANC_final.m
│
├── .gitignore
├── LICENSE
└── README.md
```

## Requirements

- MATLAB
- Signal Processing Toolbox may be required depending on the MATLAB functions used.
- Audio input files in a format supported by MATLAB, such as WAV.

Toolbox requirements may vary depending on the functions available in your MATLAB installation.

## Getting Started

### 1. Clone the Repository

Open a terminal and run:

```bash
git clone https://github.com/NWI404/Adaptive-Noise-Cancellation.git
```

### 2. Open the Project in MATLAB

Navigate to the downloaded project directory and open MATLAB.

### 3. Run the Main Program

Open the `src` folder and run:

```matlab
Adaptive_ANC_final
```

### 4. Provide Audio Input

Use your own suitable clean audio and reference noise signals through the application's available input controls.

**Note:** Audio samples are not included in this public repository. Users should provide their own audio files and ensure they have the necessary rights to use them.

### 5. Explore the GUI

Use the graphical interface to select an algorithm, configure available parameters, process the audio, and examine the resulting visualizations.

The maximum processing duration can be adjusted through the **Max duration used (s)** setting.

## Results

The `results/` directory contains generated plots and screenshots illustrating the system's operation and analysis.

These include:

- Original and noisy input waveforms.
- Noise-reduced output waveforms.
- Waveform comparisons.
- Learning curves.
- Power Spectral Density analysis.
- Noisy and cleaned signal spectrograms.
- Adaptive filter weights and misalignment.
- Algorithm comparison graphs.
- Automatic tuning curves.
- GUI screenshots.

Refer to the project report and presentation in the `docs/` directory for additional details.

## Documentation

- **Project Report:** `docs/ProjectReport_ANC.pdf`
- **Project Presentation:** `docs/ProjectPresentation_ANC.pptx`
- **Detailed Results:** `results/Detailed_ANC_Project_Report.txt`

## Applications

Adaptive noise cancellation techniques are useful in areas such as:

- Speech enhancement.
- Audio noise reduction.
- Communication systems.
- Acoustic noise cancellation.
- Biomedical signal processing.
- Real-time signal-processing research.

## Future Improvements

- Real-time microphone-based noise cancellation.
- Additional adaptive filtering algorithms.
- Improved parameter optimization.
- Enhanced GUI functionality.
- Real-time performance evaluation.

## License

This project is distributed under the MIT License. See the [LICENSE](LICENSE) file for details.

## Author

**NWI404**

GitHub: [https://github.com/NWI404](https://github.com/NWI404)

---

*Developed as a MATLAB-based Adaptive Noise Cancellation project for studying and comparing adaptive filtering techniques.*