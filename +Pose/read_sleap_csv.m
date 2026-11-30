function tablePose = read_sleap_csv(filename)
% tablePose = Pose.read_sleap_csv(filename)
% SLEAP's own csv export: one header row track, frame_idx, instance.score,
% <part>.score, <part>.x, <part>.y, ... and one row per instance.
% - One track: untracked rows (e.g. user-labeled frames) join it and the
%   body parts keep their names. Several tracks: each body part is named
%   <track>_<part> (untracked rows: untracked_<part>).
% - A frame with more than one instance of a track keeps the user-labeled
%   one (no instance score) or the one with the highest instance score.
% - Likelihood is the point score; user-labeled points get 1.
% - FrameIndex holds the 1-based frame numbers (frame_idx + 1); frames
%   without any instance are left out (Pose.align_frames pads them).

opts = detectImportOptions(filename, 'Delimiter', ',', 'NumHeaderLines', 0, ...
    'ReadVariableNames', true, 'VariableNamingRule', 'preserve');
names = string(opts.VariableNames);
if ~any(names == "frame_idx")
    error('pose:read_csv:format', 'Not a SLEAP csv file (no frame_idx column): %s', filename);
end
isTrack = names == "track";
opts = setvartype(opts, names(~isTrack), 'double');
if any(isTrack)
    opts = setvartype(opts, 'track', 'string');
end
T = readtable(filename, opts);

xNames = names(endsWith(names, ".x"));
parts = extractBefore(xNames, strlength(xNames) - 1);
parts = parts(ismember(parts + ".y", names));
if isempty(parts)
    error('pose:read_csv:format', 'No body parts (<part>.x, <part>.y columns) in %s', filename);
end

nRow = height(T);
frame = T.frame_idx;
if any(isTrack)
    track = T.track;
    track(ismissing(track)) = "";
    track = strtrim(track);
else
    track = repmat("", nRow, 1);
end
if any(names == "instance.score")
    rank = T.("instance.score");
else
    rank = nan(nRow, 1);
end
rank(isnan(rank)) = Inf;                     % user-labeled instances win

% x, y, likelihood of every part: nRow x nPart x 3
nPart = numel(parts);
values = nan(nRow, nPart, 3);
for k = 1:nPart
    values(:,k,1) = T.(parts(k) + ".x");
    values(:,k,2) = T.(parts(k) + ".y");
    if any(names == parts(k) + ".score")
        values(:,k,3) = T.(parts(k) + ".score");
    end
end
lik = values(:,:,3);
lik(isnan(lik) & ~isnan(values(:,:,1))) = 1;
values(:,:,3) = lik;

tracks = unique(track(track ~= ""), 'stable');
if numel(tracks) <= 1
    group = ones(nRow, 1);
    prefixes = "";
else
    keys = [tracks; "untracked"];
    track(track == "") = "untracked";
    [~, group] = ismember(track, keys);
    prefixes = keys + "_";
end

frames = unique(frame);                      % sorted
[~, pos] = ismember(frame, frames);
data = [];
bodyparts = strings(1, 0);
for g = 1:numel(prefixes)
    rows = find(group == g);
    if isempty(rows), continue; end
    [~, o] = sort(rank(rows), 'descend');    % best first
    rows = rows(o);
    [~, first] = unique(pos(rows), 'first');
    best = rows(first);
    block = nan(numel(frames), nPart * 3);
    for k = 1:nPart
        block(pos(best), 3*k-2:3*k) = reshape(values(best, k, :), [], 3);
    end
    data = [data block]; %#ok<AGROW>
    bodyparts = [bodyparts prefixes(g) + parts]; %#ok<AGROW>
end

bodyparts = cellstr(bodyparts);
coords = repmat({'x', 'y', 'likelihood'}, 1, numel(bodyparts));
headers = genvarname(strcat(repelem(bodyparts, 3), {'_'}, coords));
tablePose = array2table(data, 'VariableNames', headers);
tablePose.Properties.UserData = bodyparts;
tablePose.Properties.Description = filename;
tablePose = addprop(tablePose, {'Scorer','FrameIndex'}, {'table','table'});
tablePose.Properties.CustomProperties.Scorer = 'SLEAP';
tablePose.Properties.CustomProperties.FrameIndex = frames(:) + 1;
end
