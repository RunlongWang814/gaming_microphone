RAW = fullfile(tempdir, 'rawbase17');   % same folder as export_base.py / stitch1.py
J = jsondecode(fileread(fullfile(RAW, 'jobs.json')));
R = cell(numel(J),1);
for k = 1:numel(J)
    j = J(k);
    P = j.p2; C = j.c;
    DT = delaunayTriangulation(P, C);
    assert(size(DT.Points,1) == size(P,1), 'CDT added or merged points on job %d: %d vs %d', k, size(DT.Points,1), size(P,1));
    in = isInterior(DT);
    T = DT.ConnectivityList(in,:);
    a = 0.5*abs((P(T(:,2),1)-P(T(:,1),1)).*(P(T(:,3),2)-P(T(:,1),2)) - (P(T(:,3),1)-P(T(:,1),1)).*(P(T(:,2),2)-P(T(:,1),2)));
    fprintf('job %d %s ax %d pts %d tris %d area %.2f (old wall %.2f)\n', k, j.shell, j.ax, size(P,1), size(T,1), sum(a), j.area);
    R{k} = T - 1;
end
fid = fopen(fullfile(RAW, 'cdt.json'), 'w'); fprintf(fid, '%s', jsonencode(R)); fclose(fid);
