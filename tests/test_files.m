function tests = test_files
% DLC csv frame numbers and cropping; the behavior .mat file. No GUI needed.
tests = functiontests(localfunctions);
end

function t = poseTable(n)
t = table((1:n)', (11:10+n)', ones(n,1), 'VariableNames', {'paw_x','paw_y','paw_likelihood'});
t.Properties.UserData = {'paw'};
t = addprop(t, 'Scorer', 'table'); t.Properties.CustomProperties.Scorer = 'model';
end

function file = tempFile(testCase, ext)
file = [tempname ext];
addTeardown(testCase, @()deleteIfExists(file));
end

function deleteIfExists(file)
if isfile(file), delete(file); end
end

function testFullCsvKeepsFrameNumbers(testCase)
file = tempFile(testCase, '.csv');
Pose.save_csv(file, poseTable(4));
t = Pose.read_csv(file);
verifyEqual(testCase, t.Properties.CustomProperties.FrameIndex, (1:4)');
[aligned, how] = Pose.align_frames(t, 10);
verifyEqual(testCase, how, 'as is');
verifyEqual(testCase, height(aligned), 4);
end

function testMultiAnimalCsvPrefixesBodyparts(testCase)
% maDLC / SLEAP DLC export: an individuals row between scorer and bodyparts
file = tempFile(testCase, '.csv');
writelines(["scorer,M,M,M,M,M,M"
    "individuals,mouse_1,mouse_1,mouse_1,mouse_2,mouse_2,mouse_2"
    "bodyparts,nose,nose,nose,nose,nose,nose"
    "coords,x,y,likelihood,x,y,likelihood"
    "4,100.5,200.3,0.98,300.2,400.1,0.96"
    "5,101.5,NaN,0.97,301.2,401.1,0.95"], file);
t = Pose.read_csv(file);
verifyEqual(testCase, t.Properties.UserData, {'mouse_1_nose', 'mouse_2_nose'});
verifyEqual(testCase, t.Properties.VariableNames, {'mouse_1_nose_x', 'mouse_1_nose_y', ...
    'mouse_1_nose_likelihood', 'mouse_2_nose_x', 'mouse_2_nose_y', 'mouse_2_nose_likelihood'});
verifyEqual(testCase, t.mouse_2_nose_y, [400.1; 401.1]);
verifyTrue(testCase, isnan(t.mouse_1_nose_y(2)));
verifyEqual(testCase, t.Properties.CustomProperties.FrameIndex, [5; 6]);
verifyEqual(testCase, t.Properties.CustomProperties.Scorer, 'M');
end

function testCsvImageNamesAsIndex(testCase)
% SLEAP -> DLC conversion: the index column holds labeled-data image paths
file = tempFile(testCase, '.csv');
writelines(["scorer,S,S,S"; "bodyparts,paw,paw,paw"; "coords,x,y,likelihood"
    "labeled-data/v_20261111_1613/img0003.png,1.5,2.5,"
    "labeled-data/v_20261111_1613/img0004.png,3.5,4.5,"
    "labeled-data/v_20261111_1613/img0006.png,,,"], file);
t = Pose.read_csv(file);
verifyEqual(testCase, t.Properties.CustomProperties.FrameIndex, [4; 5; 7]);
verifyEqual(testCase, t.paw_x(2), 3.5);
verifyTrue(testCase, isnumeric(t.paw_likelihood) && all(isnan(t.paw_likelihood)));
[a, how] = Pose.align_frames(t, []);
verifyEqual(testCase, [string(how) height(a)], ["padded" "7"]);
end

function testSleapCsvOneTrack(testCase)
file = tempFile(testCase, '.csv');
writelines(["track,frame_idx,instance.score,nose.score,nose.x,nose.y,paw.score,paw.x,paw.y"
    ",0,,,10.0,20.0,,,"                                  % user-labeled frame
    "track_0,1,2.5,0.9,11.0,21.0,0.0,,"
    "track_0,2,2.0,0.8,12.0,22.0,0.7,5.0,6.0"
    "track_0,2,2.9,0.95,13.0,23.0,0.6,7.0,8.0"           % better duplicate
    "track_0,4,2.0,0.5,14.0,24.0,0.1,9.0,9.5"], file);
t = Pose.read_csv(file);
verifyEqual(testCase, t.Properties.UserData, {'nose', 'paw'});
verifyEqual(testCase, t.Properties.VariableNames, {'nose_x', 'nose_y', 'nose_likelihood', ...
    'paw_x', 'paw_y', 'paw_likelihood'});
verifyEqual(testCase, t.Properties.CustomProperties.Scorer, 'SLEAP');
verifyEqual(testCase, t.Properties.CustomProperties.FrameIndex, [1; 2; 3; 5]);
verifyEqual(testCase, t{1, 1:3}, [10 20 1]);              % user label: likelihood 1
verifyEqual(testCase, t{3, 1:3}, [13 23 0.95]);
verifyTrue(testCase, isnan(t.paw_x(2)));
verifyEqual(testCase, t.paw_likelihood(2), 0);
[a, how] = Pose.align_frames(t, 6);
verifyEqual(testCase, [string(how) height(a)], ["padded" "6"]);
end

function testSleapCsvSeveralTracks(testCase)
file = tempFile(testCase, '.csv');
writelines(["track,frame_idx,instance.score,nose.score,nose.x,nose.y"
    "m1,0,1,0.9,1,2"; "m2,0,1,0.8,3,4"; "m1,1,1,0.9,5,6"], file);
t = Pose.read_csv(file);
verifyEqual(testCase, t.Properties.UserData, {'m1_nose', 'm2_nose'});
verifyEqual(testCase, t.m2_nose_x, [3; NaN]);
end

function testHeaderOnlyCsvReads(testCase)
file = tempFile(testCase, '.csv');
writelines(["scorer,M,M,M"; "bodyparts,paw,paw,paw"; "coords,x,y,likelihood"], file);
t = Pose.read_csv(file);
verifyEqual(testCase, height(t), 0);
verifyEqual(testCase, t.Properties.UserData, {'paw'});
end

function testCroppedCsvWritesOriginalFrames(testCase)
file = tempFile(testCase, '.csv');
cropped = Pose.crop_table(poseTable(10), (0:9)'/10, [0.35 0.62]);   % frames 5..7
verifyEqual(testCase, cropped.paw_x, (5:7)');
Pose.save_csv(file, cropped);
lines = splitlines(strtrim(fileread(file)));
verifyTrue(testCase, startsWith(lines{4}, '4,'));   % zero-based index of frame 5
t = Pose.read_csv(file);
verifyEqual(testCase, t.Properties.CustomProperties.FrameIndex, (5:7)');
verifyEqual(testCase, t.Properties.CustomProperties.Scorer, 'model');
end

function testAlignCroppedToVideo(testCase)
file = tempFile(testCase, '.csv');
Pose.save_csv(file, Pose.crop_table(poseTable(10), (0:9)'/10, [0.35 0.62]));
t = Pose.read_csv(file);
% a video cropped the same way: shift to frames 1..3
[a, how] = Pose.align_frames(t, 3);
verifyEqual(testCase, how, 'shifted');
verifyEqual(testCase, a.paw_x, (5:7)');
verifyEqual(testCase, a.Properties.CustomProperties.FrameIndex, (1:3)');
% a full-length video: pad to its length
[a, how] = Pose.align_frames(t, 10);
verifyEqual(testCase, how, 'padded');
verifyEqual(testCase, height(a), 10);
verifyEqual(testCase, a.paw_x(5:7), (5:7)');
verifyTrue(testCase, all(isnan(a.paw_x([1:4 8:10]))));
verifyEqual(testCase, a.Properties.UserData, {'paw'});
verifyEqual(testCase, a.Properties.CustomProperties.Scorer, 'model');
% no video, or one too short: pad to the last frame number
[a, how] = Pose.align_frames(t, []);
verifyEqual(testCase, [string(how) height(a)], ["padded" "7"]);
[a, ~] = Pose.align_frames(t, 5);
verifyEqual(testCase, height(a), 7);
% the padded table saves full length again
Pose.save_csv(file, a);
verifyEqual(testCase, Pose.read_csv(file).Properties.CustomProperties.FrameIndex, (1:7)');
end

function testAlignRejectsDuplicateFrames(testCase)
t = poseTable(3);
t = addprop(t, 'FrameIndex', 'table');
t.Properties.CustomProperties.FrameIndex = [2; 2; 3];
verifyError(testCase, @()Pose.align_frames(t, []), 'pose:frames:duplicates');
end

function g = sampleBehav()
n = 10;
g.bodypart = struct('name', {'fl', 'fr'}, 'rawX', {(1:n)', (2:n+1)'}, 'rawY', {(1:n)', (3:n+2)'}, ...
    'thresh', {struct('x', 5, 'y', NaN, 'speed', NaN), struct('x', NaN, 'y', NaN, 'speed', 2)}, ...
    'x', {zeros(n,1), zeros(n,1)}, 'rising', {[2 5], 3});   % computed fields are not saved
g.selection = struct('bodypart', 2, 'trace', 'speed', 'event', 'onset', 'show', true);
g.mask = true(n, 1); g.mask(1) = false;
g.maskParam = struct('Rules', table());
g.eta = struct('ephysType', {'Raw'});
g.source = 'pose_module';
g.filename = 'C:\data\pose.csv';
g.t = (0:n-1)'/10;
g.hd = struct();
end

function testBehavRoundTrip(testCase)
file = tempFile(testCase, '.mat');
g = sampleBehav();
Behav.save_behav(file, g, struct('resolution', 42, 'minInterval', 0.3), 25);
r = Behav.read_behav(file);
verifyEqual(testCase, {r.bodypart.name}, {'fl', 'fr'});
verifyEqual(testCase, r.bodypart(2).rawY, g.bodypart(2).rawY);
verifyEqual(testCase, r.bodypart(1).thresh.x, 5);
verifyFalse(testCase, any(isfield(r.bodypart, {'x', 'rising'})));
verifyEqual(testCase, r.selection, g.selection);
verifyEqual(testCase, r.mask, g.mask);
verifyEqual(testCase, [r.resolution r.minInterval r.frameRate], [42 0.3 25]);
verifyEqual(testCase, r.source, 'pose_module');
verifyEqual(testCase, r.filename, 'C:\data\pose.csv');
verifyEqual(testCase, r.eta.ephysType, 'Raw');
verifyEmpty(testCase, r.timeRange);
end

function testBehavZoomWindowKeepsLength(testCase)
file = tempFile(testCase, '.mat');
Behav.save_behav(file, sampleBehav(), struct('resolution', 30, 'minInterval', 0.2), 25, [0.3 0.6]);
r = Behav.read_behav(file);
inside = false(10, 1); inside(4:7) = true;   % t = 0.3 .. 0.6
verifyEqual(testCase, numel(r.bodypart(1).rawX), 10);
verifyTrue(testCase, all(isnan(r.bodypart(1).rawX(~inside))));
verifyEqual(testCase, r.bodypart(1).rawX(inside), (4:7)');
verifyEqual(testCase, r.mask, inside);
verifyEqual(testCase, r.timeRange, [0.3 0.6]);
end

function testBehavRejectsOtherFiles(testCase)
file = tempFile(testCase, '.mat');
x = 1;
save(file, 'x');
verifyError(testCase, @()Behav.read_behav(file), 'behav:file:format');
Behav.save_behav(file, sampleBehav(), struct('resolution', 30, 'minInterval', 0.2), 25);
formatVersion = 3;
save(file, 'formatVersion', '-append');
verifyError(testCase, @()Behav.read_behav(file), 'behav:file:newer');
formatVersion = 1;
save(file, 'formatVersion', '-append');
verifyError(testCase, @()Behav.read_behav(file), 'behav:file:older');
f = load(file); f.formatVersion = 2; f.behav.mask = true(3, 1);
save(file, '-struct', 'f', '-v7.3');
verifyError(testCase, @()Behav.read_behav(file), 'behav:file:format');
f.fileFormat = 'KineSync Ephys'; f.behav.mask = true(10, 1);
save(file, '-struct', 'f', '-v7.3');
verifyError(testCase, @()Behav.read_behav(file), 'behav:file:format');
end

% Gait files saved before the KineSync rename are refused.
function testBehavRejectsStepSyncGaitFile(testCase)
file = tempFile(testCase, '.mat');
Behav.save_behav(file, sampleBehav(), struct('resolution', 30, 'minInterval', 0.2), 25);
f = load(file);
old = struct('fileFormat', 'StepSync gait', 'formatVersion', 2, 'gait', f.behav);
save(file, '-struct', 'old', '-v7.3');
verifyError(testCase, @()Behav.read_behav(file), 'behav:file:format');
end
