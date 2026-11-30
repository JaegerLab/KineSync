function tablePose = read_csv (filename)
% read csv format created by DeepLabCut, or SLEAP's own csv export
% Li Su, 2023/12/18
% The zero-based index column is kept as 1-based frame numbers in
% tablePose.Properties.CustomProperties.FrameIndex; a file cropped by
% KineSync starts after frame 1 (see Pose.align_frames). An index column of
% image names (labeled-data/.../img0042.png, e.g. a SLEAP file converted to
% DLC format) gives the number at the end of each name.
% Multi-animal files (an 'individuals' header row, e.g. maDLC or SLEAP's
% DLC export) name each body part <animal>_<bodypart>.
% SLEAP's csv (one header row: track, frame_idx, instance.score,
% <part>.score, <part>.x, <part>.y, ...) is read by Pose.read_sleap_csv.

fid = fopen(filename, 'r', 'n', 'UTF-8');
if fid < 0
    error('pose:read_csv:open', 'Cannot open %s', filename);
end
firstLine = fgetl(fid);
fclose(fid);
if ischar(firstLine) && any(strcmp(strtrim(split(string(firstLine), ',')), "frame_idx"))
    tablePose = Pose.read_sleap_csv(filename);
    return
end

opts = delimitedTextImportOptions;
opts.DataLines = [1 4];
txt = readmatrix(filename,opts);
if isequal(txt{2,1},'individuals')
    nHeader = 4;
    bodyparts = strcat(txt(2,:), {'_'}, txt(3,:));
else
    nHeader = 3;
    txt(4:end,:) = [];
    bodyparts = txt(2,:);
end
coords = txt(nHeader,:);
headers = genvarname(strcat(bodyparts, {'_'}, coords));

% read data; a file with headers only gives an empty table. Fixed column
% types keep columns that are empty throughout (e.g. no likelihood) as NaN;
% an index column that is not numeric (image names) is read again as text.
hasIndex = isequal(coords{1},'coords');
dataOpts = delimitedTextImportOptions('NumVariables', numel(headers), ...
    'DataLines', [nHeader+1 Inf], 'Delimiter', ',', ...
    'VariableTypes', repmat({'double'}, 1, numel(headers)));
tablePose = readtable(filename, dataOpts);
index = [];
if hasIndex && height(tablePose) > 0
    index = tablePose{:,1};
    if ~all(isfinite(index))
        dataOpts = setvartype(dataOpts, 1, 'string');
        dataOpts.SelectedVariableNames = dataOpts.VariableNames(1);
        index = readtable(filename, dataOpts);
        index = index{:,1};
    end
end
if width(tablePose) ~= numel(headers)
    tablePose = array2table(zeros(0, numel(headers)));
end

% the first column holds frame indices if its header is 'coords'
frames = (1:height(tablePose))';
if hasIndex
    frames = frameNumbers(index);
    tablePose(:,1)=[];
    headers(1)=[];
    bodyparts(1)=[];
    txt(:,1)=[];
end

tablePose.Properties.VariableNames = headers;
tablePose.Properties.UserData = unique(bodyparts,'stable');
tablePose.Properties.Description = filename; %source filename
tablePose = addprop(tablePose,{'Scorer','FrameIndex'},{'table','table'});
tablePose.Properties.CustomProperties.Scorer = txt{1,1};
tablePose.Properties.CustomProperties.FrameIndex = frames;
end

function frames = frameNumbers(col)
% 1-based frame numbers from the zero-based index column: numbers, or the
% number at the end of image names; otherwise the row order
n = numel(col);
if isnumeric(col)
    num = double(col(:));                    % plain numbers
else
    num = str2double(regexprep(string(col(:)), '^.*?(\d+)\D*$', '$1'));
end
if all(isfinite(num)) && numel(unique(num)) == n
    frames = num + 1;
else
    frames = (1:n)';
end
end
