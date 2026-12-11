%% STAMP v1.1: Spatial pSMAD Intensity Analysis Pipeline
% Spatial mapping of pSMAD intensity in developing chick foregut.

% This script processes one TIFF image and its corresponding mask. It
% subtracts a fixed background intensity, calculates mean intensity within
% spatial blocks, and generates a 2-D intensity map and 1-D intensity profiles
% along the left-right (L/R) and dorsal-ventral (D/V) axes.
%
% The user draws vertical (L/R) and horizontal (D/V) lines to define the
% center. The selected lines can be saved and reused for later runs.
%
% PREPARE THE INPUTS (in ImageJ)
%   1. Save the raw image (max intensity projected) and its matching mask
%   as TIFF files. The mask should identify the region of interest to
%   include in the analysis and exclude areas such as background, lumen,
%   etc.
%   2. Name the mask "Mask-SampleID.tif" or "Mask_SampleID.tif".
%   3. Ensure the image and mask have the same dimensions. For a
%      multi-channel TIFF, the first channel is analyzed. Change the
%      channel number accordingly.
%   4. Set the pixel size, block size, and background intensity below.
%
% INPUTS
%   1. A TIFF mask named "Mask-SampleID.tif" or "Mask_SampleID.tif".
%   2. A matching raw TIFF image containing "Max" and the sample ID.
%   3. Pixel size, block size, and background intensity, set below.
%
% OUTPUTS
%   An "Analyzed" folder containing the block intensity map, left-right
%   and dorsal-ventral profiles, Excel measurements, and saved center-line
%   coordinates.
%
% REQUIREMENTS
%   - MATLAB R2020b or later.
%   - Image Processing Toolbox (for blockproc and image display tools).
%
% VERSION
%   STAMP v1.1
%   Written by CP
%   Updated 11 November 2026

clc;          % Clear the command window
close all;    % Close all figure windows
clear all;    % Clear all variables from the workspace

%% 1. Select input files and set analysis parameters

% Select the mask file.
[maskName, dirName] = uigetfile( ...
    {'*Mask*.tif;*mask*.tif;*Mask*.tiff;*mask*.tiff', ...
     'Mask TIFF files (*.tif, *.tiff)'}, ...
    'Select the mask file');

if isequal(maskName, 0)
    error('pSMAD:NoMaskSelected', 'No mask file was selected.');
end

maskPath = fullfile(dirName, maskName);

% Extract sample ID from names such as Mask-CtrlA.tif or Mask_CtrlA.tif.
tokens = regexpi(maskName, '^Mask[-_]([^.]+)\.', 'tokens', 'once');
if isempty(tokens)
    error('pSMAD:InvalidMaskName', ...
        'Expected a mask filename such as Mask-SampleID.tif.');
end
Name_file = tokens{1};

fprintf('\n--- Processing sample: %s ---\n', Name_file);

% Set analysis parameters.
pixel = 0.325;       % Pixel size (µm/pixel)
block_size = 50;     % Averaging block size (in pixels)
background = 150;    % Background intensity to subtract

% Create output folder.
analyzedDir = fullfile(dirName, 'Analyzed');
if ~exist(analyzedDir, 'dir')
    mkdir(analyzedDir);
end

%% 2. Load and prepare image and mask

% Read and binarize the mask.
mask = imread(maskPath) > 0;

% Find a matching raw image containing "Max" and the sample ID.
allFiles = dir(fullfile(dirName, ['*' Name_file '*']));
allNames = {allFiles.name};
allNames(strcmpi(allNames, maskName)) = [];

rawIdx = find(contains(allNames, 'Max', 'IgnoreCase', true), 1);
if isempty(rawIdx)
    error('pSMAD:RawImageNotFound', ...
        'Could not find a raw image containing "Max" for sample %s.', ...
        Name_file);
end

imagePath = fullfile(dirName, allNames{rawIdx});
data = imread(imagePath, 1);

if ~isequal(size(data), size(mask))
    error('pSMAD:DimensionMismatch', ...
        'The raw image and mask dimensions do not match.');
end

fprintf('Using raw image: %s\n', allNames{rawIdx});

% Subtract background, clamp negative values to zero.
data = max(double(data) - background, 0);
data(~mask) = 0;

[Ny, Nx] = size(mask);

%% 3. Load or select center lines

linesFile = fullfile(analyzedDir, ['Lines_' Name_file '.mat']);
useSavedLines = false;

if exist(linesFile, 'file')
    reply = input(sprintf( ...
        'Lines_%s.mat found. Reuse saved lines? (y/n): ', Name_file), 's');
    useSavedLines = strcmpi(strtrim(reply), 'y');
end

if useSavedLines
    S = load(linesFile, 'x0', 'yLine');
    x0 = S.x0;
    yLine = S.yLine;
else
    figure('Color', 'w');
    imagesc(mask, []);
    hold on;

    % Select vertical line for the left-right axis.
    title(sprintf('%s: Draw vertical center line; double-click to confirm', ...
        Name_file));
    hLine = imline(gca);
    pos = wait(hLine);
    x0 = round(mean(pos(:, 1)));
    delete(hLine);
    plot([x0 x0], [1 Ny], 'r-', 'LineWidth', 2);

    % Select horizontal line for the dorsal-ventral axis.
    title(sprintf('%s: Draw horizontal center line; double-click to confirm', ...
        Name_file));
    hLine = imline(gca);
    pos = wait(hLine);
    yLine = round(mean(pos(:, 2)));
    delete(hLine);
    plot([1 Nx], [yLine yLine], 'c-', 'LineWidth', 2);

    hold off;

    save(linesFile, 'x0', 'yLine');
    fprintf('Saved center lines to %s\n', linesFile);
end

%% 4. Calculate block mean intensity

% Sum intensity and mask pixels within each block.
temp_mask2 = blockproc(double(data), [block_size block_size], ...
    @(b) sum(b.data(:)));

divide_mask2 = blockproc(double(mask), [block_size block_size], ...
    @(b) sum(b.data(:)));

% Calculate mean intensity only within masked pixels.
temp_mask2 = temp_mask2 ./ divide_mask2;
temp_mask2(divide_mask2 == 0) = NaN;

%% 5. Plot and save the block intensity map

[nBlockY, nBlockX] = size(temp_mask2);

figure('Color', 'w');
hImage = imagesc(temp_mask2);
set(hImage, 'AlphaData', ~isnan(temp_mask2));
axis image;
set(gca, 'Color', 'k');
colormap(gca, parula);

colorbarHandle = colorbar;
caxis([0 900])
ylabel(colorbarHandle, 'Mean intensity');

% Set x-tick labels, multiplying by pixel size
xTicks = round([0, size(temp_mask2, 2)] * pixel * block_size);  % Min and max x-tick positions round to closest integer
yTicks = round([0, size(temp_mask2, 1)] * pixel * block_size);  % Min and max y-tick positions round to closest integer

set(gca, 'XTick', [1, size(temp_mask2, 2)]);  % Set the x-tick positions
set(gca, 'YTick', [1, size(temp_mask2, 1)]);  % Set the y-tick positions

% Set x-tick labels and append "µm" to the last tick
xTickLabels = {num2str(xTicks(1)), [num2str(xTicks(2)) ' µm']};  % Convert to micrometers
yTickLabels = {[num2str(yTicks(2)) ' µm'], num2str(yTicks(1))};  % Convert to micrometers

set(gca, 'XTickLabel', xTickLabels);  % Set x-tick labels based on pixel size
set(gca, 'YTickLabel', yTickLabels)  % Set x-tick labels based on pixel size

ax = gca;

title(sprintf('%s: Block mean intensity', Name_file),'Interpreter', 'none');

exportgraphics(gcf, ...
    fullfile(analyzedDir, [Name_file '_BlockIntensity.tif']), ...
    'Resolution', 300);

%% 6. Calculate block coordinates and assign regions

[blockX, blockY] = meshgrid(1:nBlockX, 1:nBlockY);

% Block centers in the original image's pixel coordinates.
xPix = (blockX - 0.5) * block_size + 0.5;
yPix = (blockY - 0.5) * block_size + 0.5;

% Coordinates relative to the selected center lines, in micrometers.
xUm = (xPix - x0) * pixel;
yUm = (yPix - yLine) * pixel;

% Assign each block to a left-right and dorsal-ventral region.
leftRight = repmat("Right", size(xPix));
leftRight(xPix < x0) = "Left";

dorsalVentral = repmat("Ventral", size(yPix));
dorsalVentral(yPix <= yLine) = "Dorsal";

% Keep blocks containing at least one mask pixel.
valid = divide_mask2 > 0;

BlockTable = table( ...
    temp_mask2(valid), blockX(valid), blockY(valid), ...
    xPix(valid), yPix(valid), xUm(valid), yUm(valid), ...
    leftRight(valid), dorsalVentral(valid), ...
    'VariableNames', { ...
        'MeanIntensity', 'BlockColumn', 'BlockRow', ...
        'X_pixels', 'Y_pixels', 'X_um', 'Y_um', ...
        'LeftRight', 'DorsalVentral'});

writetable(BlockTable, ...
    fullfile(analyzedDir, [Name_file '_BlockIntensity.xlsx']));

%% 7. Calculate and plot left-right intensity profile

xPositions = unique(BlockTable.X_um);
x_profile = nan(size(xPositions));
x_profile_std = nan(size(xPositions));

for i = 1:numel(xPositions)
    values = BlockTable.MeanIntensity(BlockTable.X_um == xPositions(i));
    x_profile(i) = mean(values, 'omitnan');
    x_profile_std(i) = std(values, 0, 'omitnan');
end

figure('Color', 'w');
errorbar(xPositions, x_profile, x_profile_std, ...
    'o-', 'LineWidth', 1.5, 'MarkerSize', 5);
xline(0, '--k', 'Center');
xlabel('Left  <---  Position (µm)  --->  Right');
ylabel('Mean intensity ± SD');
title(sprintf('%s: Left-right intensity profile', Name_file),'Interpreter', 'none');
set(gca, 'FontSize', 12);
grid on;

exportgraphics(gcf, ...
    fullfile(analyzedDir, [Name_file '_LeftRightProfile.tif']), ...
    'Resolution', 300);

%% 8. Calculate and plot dorsal-ventral intensity profile

yPositions = unique(BlockTable.Y_um);
y_profile = nan(size(yPositions));
y_profile_std = nan(size(yPositions));

for i = 1:numel(yPositions)
    values = BlockTable.MeanIntensity(BlockTable.Y_um == yPositions(i));
    y_profile(i) = mean(values, 'omitnan');
    y_profile_std(i) = std(values, 0, 'omitnan');
end

figure('Color', 'w');
errorbar(yPositions, y_profile, y_profile_std, ...
    'o-', 'LineWidth', 1.5, 'MarkerSize', 5);
xline(0, '--k', 'Center');
xlabel('Dorsal  <---  Position (µm)  --->  Ventral');
ylabel('Mean intensity ± SD');
title(sprintf('%s: Dorsal-ventral intensity profile', Name_file),'Interpreter', 'none');
set(gca, 'FontSize', 12);
grid on;

exportgraphics(gcf, ...
    fullfile(analyzedDir, [Name_file '_DorsalVentralProfile.tif']), ...
    'Resolution', 300);

%% 9. Save profile measurements

LeftRightProfileTable = table( ...
    xPositions(:), x_profile(:), x_profile_std(:), ...
    'VariableNames', {'X_Distance_um', 'MeanIntensity', 'Std'});

DorsalVentralProfileTable = table( ...
    yPositions(:), y_profile(:), y_profile_std(:), ...
    'VariableNames', {'Y_Distance_um', 'MeanIntensity', 'Std'});

profileFile = fullfile(analyzedDir, [Name_file '_IntensityProfiles.xlsx']);

writetable(LeftRightProfileTable, profileFile, ...
    'Sheet', 'LeftRight');
writetable(DorsalVentralProfileTable, profileFile, ...
    'Sheet', 'DorsalVentral');