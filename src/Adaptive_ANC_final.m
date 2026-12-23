function Adaptive_ANC_Final()
% ANC_GUI_V4  Adaptive Noise Cancellation with automatic design + explained decision.
%
%   d(n) = s(n) + v(n)       primary mic   (clean voice/music + noise)
%   x(n)                     reference mic (noise only)
%   e(n) = d(n) - w'x_vec    cleaned output  (e ~ s)
%
% Algorithms : LMS, NLMS, NLMS fast-start (annealed step), RLS (growing window)
% AUTO button: tunes all four, picks the best, explains the decision in Results.
% Requires   : MATLAB R2018b+ (uifigure), Signal Processing Toolbox
%              (resample, pwelch, spectrogram).  "Save PNG" needs R2020a+.

S = [];  Sfs = [];      % uploaded voice / music
X = [];  Xfs = [];      % uploaded noise
R = struct();           % last results
AP = [];                % audio player

cS = [0.25 0.55 1.00];  cD = [1.00 0.35 0.35];   % clean / noisy colours
cE = [0.20 0.80 0.35];  cT = [1.00 0.80 0.20];   % cleaned / theory colours
codes = {'LMS','NLMS','FS','RLS'};
names = {'LMS','NLMS','NLMS fast-start','RLS'};

%% ---------------- Layout ----------------
fig  = uifigure('Name','Adaptive Noise Cancellation  (LMS / NLMS / RLS)  v4', ...
                'Position',[30 30 1400 900]);
main = uigridlayout(fig,[1 2]);
main.ColumnWidth = {300,'1x'};

ctl = uigridlayout(main,[27 1]);
ctl.RowHeight  = [repmat({21},1,26) {'1x'}];
ctl.Padding    = [8 8 8 8];
ctl.RowSpacing = 3;

uibutton(ctl,'Text','1. Load voice / music file','ButtonPushedFcn',@loadS);
lblS = uilabel(ctl,'Text','(none)','FontAngle','italic');
uibutton(ctl,'Text','2. Load noise file','ButtonPushedFcn',@loadN);
lblN = uilabel(ctl,'Text','(none)','FontAngle','italic');
uilabel(ctl,'Text','Algorithm (for RUN)');
ddAlg = uidropdown(ctl,'Items',names,'ItemsData',codes,'Value','RLS', ...
                   'ValueChangedFcn',@onAlgo);
uilabel(ctl,'Text','Filter length M (taps)');
edM = uieditfield(ctl,'numeric','Value',32,'Limits',[2 512], ...
                  'RoundFractionalValues','on','ValueChangedFcn',@updateHint);
lblMu = uilabel(ctl,'Text','Forgetting factor lambda');
edMu = uieditfield(ctl,'numeric','Value',0.9999,'Limits',[1e-6 2], ...
                   'ValueDisplayFormat','%.6g');
chkAuto  = uicheckbox(ctl,'Text','Auto-tune step size / lambda','Value',true);
chkAutoM = uicheckbox(ctl,'Text','Auto-select filter length M','Value',true);
chkBlind = uicheckbox(ctl,'Text','Blind tuning (no clean signal needed)','Value',true);
uilabel(ctl,'Text','Input SNR at primary mic (dB)');
edSNR = uieditfield(ctl,'numeric','Value',0);
uilabel(ctl,'Text','Max duration used (s)');
edDur = uieditfield(ctl,'numeric','Value',10,'Limits',[1 120]);
uilabel(ctl,'Text','Noise path to primary mic');
ddPath = uidropdown(ctl,'Items',{'Static room path','Changing path (tests tracking)', ...
                                 'Direct (no path)'},'Value','Static room path');

row = uigridlayout(ctl,[1 2]); row.Padding = [0 0 0 0];
uibutton(row,'Text','3a. RUN','FontWeight','bold','BackgroundColor',[0.2 0.6 0.3], ...
         'FontColor','w','ButtonPushedFcn',@runANC);
uibutton(row,'Text','3b. AUTO (best)','FontWeight','bold','BackgroundColor',[0.2 0.4 0.7], ...
         'FontColor','w','ButtonPushedFcn',@runAuto);

uilabel(ctl,'Text','Play audio:');
row = uigridlayout(ctl,[1 3]); row.Padding = [0 0 0 0];
uibutton(row,'Text','Clean', 'ButtonPushedFcn',@(~,~)playSig('s'));
uibutton(row,'Text','Noisy', 'ButtonPushedFcn',@(~,~)playSig('d'));
uibutton(row,'Text','Cleaned','ButtonPushedFcn',@(~,~)playSig('e'));
uibutton(ctl,'Text','Stop audio','ButtonPushedFcn',@stopAudio);
row = uigridlayout(ctl,[1 4]); row.Padding = [0 0 0 0];
uibutton(row,'Text','Save WAV','ButtonPushedFcn',@saveWav);
uibutton(row,'Text','Save PNG','ButtonPushedFcn',@savePng);
uibutton(row,'Text','Report .txt','ButtonPushedFcn',@saveReport);
uibutton(row,'Text','Export All Results','ButtonPushedFcn',@exportAllResults);
uibutton(ctl,'Text','Export to workspace (Simulink)','ButtonPushedFcn',@exportWS);
uilabel(ctl,'Text','Results & decision','FontWeight','bold');
txt = uitextarea(ctl,'Editable','off','Value',{'Load both files, then press RUN or AUTO.'});

tg   = uitabgroup(main);
tab1 = uitab(tg,'Title','Waveforms');
tab2 = uitab(tg,'Title','Analysis');
tab3 = uitab(tg,'Title','Filter weights');
tab4 = uitab(tg,'Title','Algorithm comparison');
tab5 = uitab(tg,'Title','Auto-tune curves');
tab6 = uitab(tg,'Title','Decision & report');

g1 = uigridlayout(tab1,[4 1]);
a11 = uiaxes(g1); a12 = uiaxes(g1); a13 = uiaxes(g1); a14 = uiaxes(g1);
g2 = uigridlayout(tab2,[2 2]);
aLC = uiaxes(g2); aPSD = uiaxes(g2); aSD = uiaxes(g2); aSE = uiaxes(g2);
g3 = uigridlayout(tab3,[2 1]);
aW = uiaxes(g3); aMis = uiaxes(g3);
g4 = uigridlayout(tab4,[2 1]); g4.RowHeight = {'1x',190};
aCmp = uiaxes(g4);
tbl = uitable(g4,'ColumnName',{'Algorithm','Tuned mu / lambda','M (taps)', ...
              'SNR out whole file (dB)','SNR out steady (dB)','Improvement steady (dB)', ...
              'Convergence (ms)','CPU time (s)'});
g5 = uigridlayout(tab5,[2 2]);
aT = [uiaxes(g5) uiaxes(g5) uiaxes(g5) uiaxes(g5)];
g6 = uigridlayout(tab6,[1 1]);
txtBig = uitextarea(g6,'Editable','off','FontName','Consolas','FontSize',14, ...
                    'Value',{'Run the program to see the decision.'});

updateHint();

%% ---------------- Callbacks ----------------
    function loadS(~,~)
        [f,p] = uigetfile({'*.wav;*.mp3;*.flac;*.m4a;*.ogg','Audio files'}, ...
                          'Select voice / music file');
        figure(fig);
        if isequal(f,0), return; end
        [S,Sfs] = audioread(fullfile(p,f));
        lblS.Text = f;
    end

    function loadN(~,~)
        [f,p] = uigetfile({'*.wav;*.mp3;*.flac;*.m4a;*.ogg','Audio files'}, ...
                          'Select noise file');
        figure(fig);
        if isequal(f,0), return; end
        [X,Xfs] = audioread(fullfile(p,f));
        lblN.Text = f;
    end

    function onAlgo(~,~)
        switch ddAlg.Value
            case 'LMS',  edMu.Value = 0.016/edM.Value;
            case 'NLMS', edMu.Value = 0.01;
            case 'FS',   edMu.Value = 0.003;
            case 'RLS',  edMu.Value = 0.9999;
        end
        updateHint();
    end

    function updateHint(~,~)
        switch ddAlg.Value
            case 'LMS',  lblMu.Text = sprintf('Step size mu  (stable if < %.4g)',2/(3*edM.Value));
            case 'NLMS', lblMu.Text = 'Step size mu  (0 < mu < 2)';
            case 'FS',   lblMu.Text = 'Final step size mu  (starts 0.5, decays)';
            case 'RLS',  lblMu.Text = 'Forgetting factor lambda  (window = 1/(1-lambda))';
        end
    end

    function P = prepare()
        P = [];
        if isempty(S) || isempty(X)
            uialert(fig,'Load both the voice/music file and the noise file first.','Missing file');
            return;
        end
        fs = Sfs;
        s = mean(S,2);
        s = s(1:min(end,round(edDur.Value*fs)));
        s = s / max(abs(s));  N = numel(s);

        x = mean(X,2);
        if Xfs ~= fs, x = resample(x,fs,Xfs); end
        x = repmat(x,ceil(N/numel(x)),1);  x = x(1:N);
        x = x - mean(x);  x = x / std(x);                 % sigma_x^2 = 1

        h1 = [0 0 0.6 0.3 -0.2 0.1 0.05]';                % room path
        h2 = [0 0 0 0.5 -0.4 0.25 0.1 -0.05]';            % path after change
        chg = false;
        switch ddPath.Value
            case 'Direct (no path)'
                v0 = x;  h1 = 1;  h2 = 1;
            case 'Static room path'
                v0 = filter(h1,1,x);  h2 = h1;
            otherwise
                chg = true;  Nh = floor(N/2);
                v1 = filter(h1,1,x);  v2 = filter(h2,1,x);
                v0 = [v1(1:Nh); v2(Nh+1:N)];
        end
        k = sqrt(sum(s.^2) / (sum(v0.^2) * 10^(edSNR.Value/10)));
        v = k*v0;
        P = struct('s',s,'x',x,'v',v,'d',s+v,'k',k,'h1',h1,'h2',h2, ...
                   'fs',fs,'N',N,'chg',chg);
    end

    function ok = checkStable(algo,M,p)
        ok = true;
        switch algo
            case 'LMS'
                if p >= 2/(3*M)
                    uialert(fig,sprintf('mu = %.4g is unstable. Use mu < %.4g  (= 2/(3*M*sigma_x^2)).',p,2/(3*M)),'Unstable step size'); ok = false;
                end
            case 'NLMS'
                if p >= 2
                    uialert(fig,'NLMS needs 0 < mu < 2.','Unstable step size'); ok = false;
                end
            case 'FS'
                if p > 0.5
                    uialert(fig,'Fast-start NLMS needs 0 < final mu <= 0.5.','Bad step size'); ok = false;
                end
            case 'RLS'
                if p <= 0.9 || p >= 1
                    uialert(fig,'RLS needs 0.9 < lambda < 1 (e.g. 0.9999).','Bad forgetting factor'); ok = false;
                end
        end
    end

    function runANC(~,~)
        P = prepare();  if isempty(P), return; end
        algo = ddAlg.Value;  M0 = edM.Value;
        ia = find(strcmp(codes,algo));
        if ~chkAuto.Value && ~checkStable(algo,M0,edMu.Value), return; end
        dlg = uiprogressdlg(fig,'Title','Running canceller','Message','Starting...','Cancelable','on');
        guard = onCleanup(@() closeDlg(dlg));   %#ok<NASGU>
        opt = struct('tune',chkAuto.Value,'p',edMu.Value,'sweepM',chkAutoM.Value, ...
                     'blind',chkBlind.Value);
        res = optimise(P,algo,M0,opt,dlg,[]);
        if isempty(res), return; end
        closeDlg(dlg);
        edMu.Value = res.p;  edM.Value = res.M;  updateHint();
        if ~isempty(res.pg)
            plotTune(aT(ia),algo,res.pg,res.snr,res.ib,cT);  title(aT(ia),names{ia});
        end
        bound = NaN;
        if ~P.chg, bound = metricsOf(P,offlineLS(P.x,P.d,res.M)).snrOut; end
        dec = decisionSingle(names{ia},algo,res,opt,bound,metricsOf(P,res.out.e).snrOut);
        showResults(P,algo,res,dec,tab1);
    end

    function runAuto(~,~)
        P = prepare();  if isempty(P), return; end
        M0 = edM.Value;  blind = chkBlind.Value;
        dlg = uiprogressdlg(fig,'Title','Automatic design','Message','Starting...','Cancelable','on');
        guard = onCleanup(@() closeDlg(dlg));   %#ok<NASGU>
        res4 = cell(1,4);  Ac = cell(1,4);
        for i = 1:4
            dlg.Message = sprintf('Auto-tuning %s (%d of 4)...',names{i},i);
            opt = struct('tune',true,'p',[],'sweepM',false,'blind',blind);
            res4{i} = optimise(P,codes{i},M0,opt,dlg,[]);
            if isempty(res4{i}), return; end
            plotTune(aT(i),codes{i},res4{i}.pg,res4{i}.snr,res4{i}.ib,cT);  title(aT(i),names{i});
            Ac{i} = fillA(P,names{i},codes{i},res4{i},blind);
        end
        A = [Ac{:}];
        [~,win] = max([A.score]);
        rw = res4{win};
        if chkAutoM.Value
            dlg.Message = sprintf('Choosing filter length for %s...',names{win});
            opt = struct('tune',true,'p',[],'sweepM',true,'blind',blind);
            rw = optimise(P,codes{win},M0,opt,dlg,res4{win});
            if isempty(rw), return; end
            A(win) = fillA(P,names{win},codes{win},rw,blind);
        end
        closeDlg(dlg);

        bound = NaN;
        if ~P.chg, bound = metricsOf(P,offlineLS(P.x,P.d,rw.M)).snrOut; end

        % ---- comparison table + chart
        outs = cellfun(@(r) r.out.e,res4,'UniformOutput',false);  outs{win} = rw.out.e;
        nR = 4 + ~P.chg;
        data = cell(nR,8);  impWhole = zeros(1,nR);  impSS = zeros(1,nR);
        for i = 1:4
            mi = metricsOf(P,outs{i});
            impWhole(i) = mi.snrOut-mi.snrIn;  impSS(i) = mi.snrOutSS-mi.snrInSS;
            nm = names{i};  if i == win, nm = [nm '  <== CHOSEN']; end
            data(i,:) = {nm,paramStr(codes{i},A(i).p),A(i).M,round(mi.snrOut,2), ...
                         round(mi.snrOutSS,2),round(impSS(i),2),round(A(i).conv,1),round(A(i).cpu,1)};
        end
        if ~P.chg
            tic;  el = offlineLS(P.x,P.d,rw.M);  tl = toc;
            ml = metricsOf(P,el);
            impWhole(nR) = ml.snrOut-ml.snrIn;  impSS(nR) = ml.snrOutSS-ml.snrInSS;
            data(nR,:) = {'Offline LS (static limit)','-',rw.M,round(ml.snrOut,2), ...
                          round(ml.snrOutSS,2),round(impSS(nR),2),NaN,round(tl,1)};
        end
        tbl.Data = data;
        cla(aCmp);
        b = bar(aCmp,[impWhole(:) impSS(:)]);
        for q = 1:2
            lab = arrayfun(@(v) sprintf('%.1f',v),b(q).YData,'UniformOutput',false);
            text(aCmp,b(q).XEndPoints,b(q).YEndPoints,lab,'HorizontalAlignment','center', ...
                 'VerticalAlignment','bottom','FontSize',10);
        end
        lbl = [names {'Offline LS'}];
        set(aCmp,'XTick',1:nR,'XTickLabel',lbl(1:nR));
        legend(aCmp,'Whole file','Steady state (2nd half)','Location','northwest');
        title(aCmp,sprintf('SNR improvement (dB), each algorithm auto-tuned, Fs = %d Hz',P.fs));
        ylabel(aCmp,'dB'); grid(aCmp,'on');

        ddAlg.Value = codes{win};  edMu.Value = rw.p;  edM.Value = rw.M;  updateHint();
        dec = decisionAuto(A,win,bound,blind,rw,P.chg);
        showResults(P,codes{win},rw,dec,tab4);
    end

    function showResults(P,algo,res,decisionL,selTab)
        p = res.p;  M = res.M;  out = res.out;
        e = out.e;  y = out.y;  w = out.w;  Wsnap = out.Wsnap;  snapIdx = out.snapIdx;
        s = P.s;  d = P.d;  N = P.N;  fs = P.fs;
        ia = find(strcmp(codes,algo));
        m  = metricsOf(P,e);
        tc = convTime(P,e);

        % ---- theory (sigma_x^2 = 1)
        switch algo
            case 'LMS',  Madj = p*M/2;            tau = 1/(2*p);
            case 'RLS',  Madj = M*(1-p)/(1+p);    tau = 1/(1-p);
            otherwise,   Madj = p/(2-p);          tau = M/(2*p);
        end
        resTheory = 10*log10(Madj*mean(s.^2));      % expected residual level (dB)

        R = struct('s',s,'d',d,'e',e,'y',y,'x',P.x,'fs',fs,'report',{{}});

        % ================= Tab 1: waveforms =================
        t = (0:N-1)'/fs;
        plotEnv(a11,t,s,cS);  title(a11,'Original clean signal s(n)');
        legend(a11,'Clean signal s(n)','Location','best');
        plotEnv(a12,t,d,cD);  title(a12,'Noisy primary input d(n) = s(n) + v(n)');
        legend(a12,'Noisy input d(n)','Location','best');
        plotEnv(a13,t,e,cE);  title(a13,'Cleaned output e(n)');
        legend(a13,'Cleaned output e(n)','Location','best');
        yl = [-1 1]*max(abs(d))*1.05;
        for a = [a11 a12 a13]
            ylim(a,yl); xlim(a,[0 t(end)]); xlabel(a,'Time (s)'); ylabel(a,'Amplitude'); grid(a,'on');
        end
        t0 = round(0.75*N);  idx = t0:min(N,t0+round(0.025*fs));
        cla(a14);
        plot(a14,t(idx),d(idx),'Color',cD,'LineWidth',0.8); hold(a14,'on');
        plot(a14,t(idx),s(idx),'Color',cS,'LineWidth',2);
        plot(a14,t(idx),e(idx),'--','Color',cE,'LineWidth',1.6); hold(a14,'off');
        legend(a14,'Noisy d','Clean s','Cleaned e','Location','eastoutside');
        title(a14,'Zoom (25 ms, steady state): cleaned e(n) should lie on clean s(n)');
        xlabel(a14,'Time (s)'); ylabel(a14,'Amplitude'); grid(a14,'on');

        % ================= Tab 2: analysis =================
        wl = max(round(0.05*fs),16);
        lc0 = 10*log10(movmean(P.v.^2,wl)+eps);
        lc1 = 10*log10(movmean((e-s).^2,wl)+eps);
        stp = max(1,floor(N/4000));  ii = 1:stp:N;
        cla(aLC);
        plot(aLC,t(ii),lc0(ii),'Color',cD,'LineWidth',1.2); hold(aLC,'on');
        plot(aLC,t(ii),lc1(ii),'Color',cE,'LineWidth',1.2);
        plot(aLC,[0 t(end)],[resTheory resTheory],'--','Color',cT,'LineWidth',1.2);
        if P.chg, plot(aLC,[t(end)/2 t(end)/2],ylim(aLC),':','Color',[0.7 0.7 0.7]); end
        hold(aLC,'off');
        title(aLC,'Learning curve: residual noise power');
        legend(aLC,'Before: v^2','After: (e-s)^2','Theory (steady state)','Location','best');
        xlabel(aLC,'Time (s)'); ylabel(aLC,'dB'); grid(aLC,'on');

        nf = 1024;
        [Ps_,f] = pwelch(s,hann(nf),nf/2,nf,fs);
        Pd_ = pwelch(d,hann(nf),nf/2,nf,fs);
        Pe_ = pwelch(e,hann(nf),nf/2,nf,fs);
        cla(aPSD);
        plot(aPSD,f/1000,10*log10(Ps_+eps),'Color',cS,'LineWidth',1.2); hold(aPSD,'on');
        plot(aPSD,f/1000,10*log10(Pd_+eps),'Color',cD,'LineWidth',1.2);
        plot(aPSD,f/1000,10*log10(Pe_+eps),'Color',cE,'LineWidth',1.2); hold(aPSD,'off');
        title(aPSD,'Power spectral density'); legend(aPSD,'Clean','Noisy','Cleaned');
        xlabel(aPSD,'Frequency (kHz)'); ylabel(aPSD,'dB/Hz'); grid(aPSD,'on');

        [Sd,F,T] = spectrogram(d,hann(1024),512,1024,fs);
        Se = spectrogram(e,hann(1024),512,1024,fs);
        Sdb = 10*log10(abs(Sd).^2+eps);  Seb = 10*log10(abs(Se).^2+eps);
        cm = max(Sdb(:));  cl = [cm-90 cm];
        imagesc(aSD,T,F/1000,Sdb); set(aSD,'YDir','normal','CLim',cl);
        title(aSD,'Spectrogram: noisy d(n)'); xlabel(aSD,'Time (s)'); ylabel(aSD,'kHz');
        imagesc(aSE,T,F/1000,Seb); set(aSE,'YDir','normal','CLim',cl);
        title(aSE,'Spectrogram: cleaned e(n)'); xlabel(aSE,'Time (s)'); ylabel(aSE,'kHz');
        colormap(aSD,parula); colormap(aSE,parula);

        % ================= Tab 3: weights =================
        Nh = floor(N/2);
        wo1 = P.k*padTo(P.h1,M);  wo2 = P.k*padTo(P.h2,M);
        woEnd = wo1;  if P.chg, woEnd = wo2; end
        cla(aW);
        stem(aW,0:M-1,woEnd,'Color',cT,'LineWidth',1.4); hold(aW,'on');
        stem(aW,0:M-1,w,'filled','Color',cS); hold(aW,'off');
        legend(aW,'Ideal k*h (end of file)','Learned w','Location','best');
        title(aW,'Final filter weights'); xlabel(aW,'Tap index'); ylabel(aW,'Weight'); grid(aW,'on');

        Wo = repmat(wo1,1,numel(snapIdx));
        if P.chg, late = snapIdx > Nh;  Wo(:,late) = repmat(wo2,1,nnz(late)); end
        mis = 10*log10(sum((Wsnap-Wo).^2,1) ./ sum(Wo.^2,1) + eps);
        cla(aMis);
        plot(aMis,snapIdx/fs,mis,'Color',cE,'LineWidth',1.3);
        if P.chg, hold(aMis,'on'); plot(aMis,[Nh Nh]/fs,ylim(aMis),':','Color',[0.7 0.7 0.7]); hold(aMis,'off'); end
        title(aMis,'Weight error (misalignment) = ||w - w_ideal||^2 / ||w_ideal||^2');
        xlabel(aMis,'Time (s)'); ylabel(aMis,'dB'); grid(aMis,'on');

        % ================= Results text =================
        L = decisionL(:)';
        L = [L, {'', '---------------- RESULT ----------------', ...
            sprintf('Fs = %d Hz,  N = %d samples (%.1f s)',fs,N,N/fs), ...
            sprintf('%s, M = %d, %s',names{ia},M,paramStr(algo,p)), ...
            sprintf('CPU time of final run: %.1f s',out.t), ...
            '', ...
            'Whole file:', ...
            sprintf('  SNR in  : %6.2f dB',m.snrIn), ...
            sprintf('  SNR out : %6.2f dB',m.snrOut), ...
            sprintf('  Improve : %6.2f dB',m.snrOut-m.snrIn), ...
            'Steady state (2nd half):', ...
            sprintf('  SNR in  : %6.2f dB',m.snrInSS), ...
            sprintf('  SNR out : %6.2f dB',m.snrOutSS), ...
            sprintf('  Improve : %6.2f dB  (= ERLE)',m.snrOutSS-m.snrInSS), ...
            sprintf('Convergence (90%% of final): %.1f ms',tc), ...
            '', ...
            'Theory (sigma_x^2 = 1), static path:', ...
            sprintf('  Misadjustment = %.4f',Madj), ...
            sprintf('  Expected SNR out ~ %.1f dB',-10*log10(Madj)), ...
            sprintf('  Time constant ~ %.0f samples = %.1f ms',tau,1000*tau/fs)}];
        R.report = L;
        txt.Value = L;  txtBig.Value = L;
        tg.SelectedTab = selTab;
    end

    function playSig(which)
        if ~isfield(R,'s'), return; end
        stopAudio();
        sig = R.(which);
        AP = audioplayer(sig/max(1,max(abs(sig))),R.fs);
        play(AP);
    end

    function stopAudio(~,~)
        if ~isempty(AP) && isvalid(AP), stop(AP); end
    end

    function saveWav(~,~)
        if ~isfield(R,'e'), return; end
        [f,p] = uiputfile('cleaned.wav','Save cleaned audio');
        figure(fig);
        if isequal(f,0), return; end
        audiowrite(fullfile(p,f),R.e/max(1,max(abs(R.e))),R.fs);
    end

    function savePng(~,~)
        [f,p] = uiputfile('anc_results.png','Save window as image');
        figure(fig);
        if isequal(f,0), return; end
        try
            exportapp(fig,fullfile(p,f));
        catch
            uialert(fig,'Saving the window as an image needs MATLAB R2020a or later.','Not supported');
        end
    end

    function exportAllResults(~,~)
        if ~isfield(R,'report') || isempty(R.report)
            uialert(fig,'Run RUN or AUTO first so that the results are available.','No results');
            return;
        end
        p = uigetdir(pwd,'Choose folder for all ANC results');
        figure(fig);
        if isequal(p,0), return; end

        % Every plot in the six GUI tabs. Empty axes are skipped.
        ax = {a11,a12,a13,a14, ...
              aLC,aPSD,aSD,aSE, ...
              aW,aMis,aCmp, ...
              aT(1),aT(2),aT(3),aT(4)};
        files = {'01_Original_Clean_Signal.png', ...
                 '02_Noisy_Primary_Input.png', ...
                 '03_Cleaned_Output.png', ...
                 '04_Waveform_Comparison_Zoom.png', ...
                 '05_Analysis_Learning_Curve.png', ...
                 '06_Analysis_Power_Spectral_Density.png', ...
                 '07_Analysis_Noisy_Spectrogram.png', ...
                 '08_Analysis_Cleaned_Spectrogram.png', ...
                 '09_Filter_Weights.png', ...
                 '10_Filter_Weight_Misalignment.png', ...
                 '11_Algorithm_Comparison.png', ...
                 '12_AutoTune_LMS.png', ...
                 '13_AutoTune_NLMS.png', ...
                 '14_AutoTune_NLMS_FastStart.png', ...
                 '15_AutoTune_RLS.png'};
        saved = 0;
        skipped = {};
        try
            for q = 1:numel(ax)
                if isempty(ax{q}.Children)
                    skipped{end+1} = files{q}; %#ok<AGROW>
                else
                    exportgraphics(ax{q},fullfile(p,files{q}),'Resolution',300);
                    saved = saved + 1;
                end
            end

            % Save the algorithm comparison table when AUTO has populated it.
            if ~isempty(tbl.Data)
                headers = tbl.ColumnName;
                writecell([headers; tbl.Data],fullfile(p,'Algorithm_Comparison_Table.csv'));
            end

            % Separate plain-text decision and report.
            fid = fopen(fullfile(p,'Decision_and_Report.txt'),'w');
            if fid < 0, error('Could not create Decision_and_Report.txt'); end
            reportLines = R.report;
            for q = 1:numel(reportLines)
                fprintf(fid,'%s\n',reportLines{q});
            end
            fclose(fid);

            msg = sprintf('%d graph(s) exported at 300 dpi, plus Decision_and_Report.txt.',saved);
            if ~isempty(tbl.Data)
                msg = [msg ' Algorithm_Comparison_Table.csv was also saved.'];
            end
            if ~isempty(skipped)
                msg = [msg sprintf('\n\n%d graph(s) were empty and skipped. Run AUTO to generate all four auto-tune curves and the algorithm comparison graph.',numel(skipped))];
            end
            uialert(fig,msg,'Export complete','Icon','success');
        catch ME
            uialert(fig,sprintf('Export failed: %s',ME.message),'Export error');
        end
    end

    function saveReport(~,~)
        if ~isfield(R,'report') || isempty(R.report), return; end
        [f,p] = uiputfile('anc_report.txt','Save report');
        figure(fig);
        if isequal(f,0), return; end
        fid = fopen(fullfile(p,f),'w');
        for q = 1:numel(R.report), fprintf(fid,'%s\n',R.report{q}); end
        fclose(fid);
    end

    function exportWS(~,~)
        if ~isfield(R,'e'), return; end
        t = (0:numel(R.d)-1)'/R.fs;
        assignin('base','anc_d',[t R.d]);     % primary input   (From Workspace)
        assignin('base','anc_x',[t R.x]);     % reference noise (From Workspace)
        assignin('base','anc_fs',R.fs);
        uialert(fig,'Exported anc_d, anc_x, anc_fs to the base workspace.','Exported','Icon','success');
    end
end

%% ================= Local functions =================
function closeDlg(dlg)
try, if isvalid(dlg), close(dlg); end, catch, end
end

function [e,y,w,Wsnap,snapIdx] = adaptiveFilter(x,d,M,p,algo,dlg)
% algo: 'LMS' | 'NLMS' | 'FS' (NLMS fast-start, step decays 0.5 -> p) | 'RLS'
% RLS uses a growing window: lambda(n) = 1 - 1/min(n, W), W = 1/(1-p).
% Returns e = [] if the user cancels.
N  = numel(x);
w  = zeros(M,1);  xb = zeros(M,1);
e  = zeros(N,1);  y  = zeros(N,1);
K  = max(1,floor(N/1500));                       % weight snapshot spacing
nS = floor(N/K);  Wsnap = zeros(M,nS);  snapIdx = (1:nS)*K;  js = 1;
if strcmp(algo,'RLS'), Pm = eye(M)/0.01;  Wmax = 1/(1-p); end
ta = 50*M;                                       % anneal time (samples) for 'FS'
for n = 1:N
    xb = [x(n); xb(1:end-1)];
    y(n) = w.'*xb;
    e(n) = d(n) - y(n);                          % a priori error
    switch algo
        case 'LMS'
            w = w + p*e(n)*xb;
        case 'NLMS'
            w = w + (p/(1e-6 + xb.'*xb))*e(n)*xb;
        case 'FS'
            mu = p + (0.5-p)*exp(-n/ta);
            w = w + (mu/(1e-6 + xb.'*xb))*e(n)*xb;
        case 'RLS'
            lam = 1 - 1/min(max(n,2*M),Wmax);
            Px = Pm*xb;
            kg = Px/(lam + xb.'*Px);
            w  = w + kg*e(n);
            Pm = (Pm - kg*Px.')/lam;
            if mod(n,2000)==0, Pm = (Pm+Pm.')/2; end
    end
    if js <= nS && n == snapIdx(js), Wsnap(:,js) = w; js = js + 1; end
    if mod(n,20000)==0 && ~isempty(dlg)
        if dlg.CancelRequested, e = []; return; end
        dlg.Value = n/N;
    end
end
end

function g = paramGrid(algo,M)
switch algo
    case 'LMS',  g = (2/(3*M))*[0.3 0.1 0.03 0.01 0.003 0.001 0.0003];
    case 'NLMS', g = [0.3 0.1 0.03 0.01 0.003 0.001];
    case 'FS',   g = [0.03 0.01 0.003 0.001 0.0003 0.0001];
    case 'RLS',  g = 1 - 1./[300 1000 3000 1e4 3e4 1e5 3e5 1e6];
end
end

function u = toU(algo,p)       % parameter -> log axis
if strcmp(algo,'RLS'), u = -log10(1-p); else, u = log10(p); end
end

function p = fromU(algo,u)     % log axis -> parameter
if strcmp(algo,'RLS'), p = 1 - 10.^(-u); else, p = 10.^u; end
end

function ok = validParam(algo,M,p)
switch algo
    case 'LMS',  ok = p > 1e-8 & p < 0.9*(2/(3*M));
    case 'NLMS', ok = p > 1e-6 & p < 1.9;
    case 'FS',   ok = p > 1e-6 & p <= 0.5;
    case 'RLS',  ok = p < 1 & (1./(1-p)) >= 50 & (1./(1-p)) <= 1e7;
end
end

function c = refineCands(algo,M,px,sx)
% finer points around the best trial, or beyond the edge if the best is at an edge
[u,o] = sort(toU(algo,px));  s = sx(o);
[~,ib] = max(s);
if ib == 1,           un = u(1) - [0.5 1.0];
elseif ib == numel(u), un = u(end) + [0.5 1.0];
else,                 un = [(u(ib-1)+u(ib))/2, (u(ib)+u(ib+1))/2];
end
c = fromU(algo,un);
c = c(validParam(algo,M,c));
end

function sc = scoreOf(P,e,blind)
% blind: output power only (no clean signal needed); otherwise true SNR
if blind, sc = -10*log10(mean(e.^2)+eps); else, sc = snrdb(P.s,e-P.s); end
end

function [pbest,out,pg,snrv,ib] = tuneAlgo(P,M,algo,dlg,blind)
% Tries a grid of step sizes / forgetting factors, then refines around the best.
% out = [] if cancelled.
queue = paramGrid(algo,M);
px = [];  sel = [];  snrv = [];  best = -inf;  out = [];  pbest = queue(1);
refined = false;  k = 0;
while ~isempty(queue)
    p = queue(1);  queue(1) = [];  k = k + 1;
    if ~isempty(dlg), dlg.Message = sprintf('Auto-tuning %s: trial %d',algo,k); end
    tic;
    [e,y,w,Wsnap,snapIdx] = adaptiveFilter(P.x,P.d,M,p,algo,dlg);
    tr = toc;
    if isempty(e), out = []; return; end
    px(end+1) = p;                              %#ok<AGROW>
    sel(end+1) = scoreOf(P,e,blind);            %#ok<AGROW>
    snrv(end+1) = snrdb(P.s,e-P.s);             %#ok<AGROW>
    if sel(end) > best
        best = sel(end);  pbest = p;
        out = struct('e',e,'y',y,'w',w,'Wsnap',Wsnap,'snapIdx',snapIdx,'t',tr);
    end
    if isempty(queue) && ~refined
        refined = true;
        queue = refineCands(algo,M,px,sel);
    end
end
[~,o] = sort(toU(algo,px));
pg = px(o);  snrv = snrv(o);  sel = sel(o);
[~,ib] = max(sel);
pbest = pg(ib);
end

function res = optimise(P,algo,M0,opt,dlg,pre)
% Stage 1: step size / lambda at length M0 (tuned, or manual, or taken from 'pre').
% Stage 2 (opt.sweepM): filter length sweep with the parameter fixed, then re-tune.
res = [];
if ~isempty(pre)
    r1 = pre;
elseif opt.tune
    [p,out,pg,snrv,ib] = tuneAlgo(P,M0,algo,dlg,opt.blind);
    if isempty(out), return; end
    r1 = struct('p',p,'out',out,'pg',pg,'snr',snrv,'ib',ib,'M',M0,'Mlist',[],'Msnr',[]);
else
    if ~isempty(dlg), dlg.Message = 'Running...'; end
    tic;
    [e,y,w,Wsnap,snapIdx] = adaptiveFilter(P.x,P.d,M0,opt.p,algo,dlg);
    if isempty(e), return; end
    out = struct('e',e,'y',y,'w',w,'Wsnap',Wsnap,'snapIdx',snapIdx,'t',toc);
    r1 = struct('p',opt.p,'out',out,'pg',[],'snr',[],'ib',[],'M',M0,'Mlist',[],'Msnr',[]);
end
res = r1;
if ~opt.sweepM, return; end

cand = unique([8 12 16 24 32 48 64 96 M0]);
cand = cand(cand <= 512);
bestSel = -inf;  Msnr = zeros(size(cand));  bo = [];  Mb = M0;
for i = 1:numel(cand)
    Mc = cand(i);
    if ~isempty(dlg), dlg.Message = sprintf('Filter length trial M = %d',Mc); end
    if Mc == M0
        out = r1.out;
    else
        if strcmp(algo,'LMS') && ~validParam(algo,Mc,r1.p), Msnr(i) = NaN; continue; end
        tic;
        [e,y,w,Wsnap,snapIdx] = adaptiveFilter(P.x,P.d,Mc,r1.p,algo,dlg);
        if isempty(e), res = []; return; end
        out = struct('e',e,'y',y,'w',w,'Wsnap',Wsnap,'snapIdx',snapIdx,'t',toc);
    end
    Msnr(i) = snrdb(P.s,out.e-P.s);
    sc = scoreOf(P,out.e,opt.blind);
    if sc > bestSel, bestSel = sc;  bo = out;  Mb = Mc; end
end
res.Mlist = cand;  res.Msnr = Msnr;
if Mb ~= M0
    res.M = Mb;  res.out = bo;
    if opt.tune
        [p,out,pg,snrv,ib] = tuneAlgo(P,Mb,algo,dlg,opt.blind);
        if isempty(out), res = []; return; end
        res.p = p;  res.out = out;  res.pg = pg;  res.snr = snrv;  res.ib = ib;
    end
end
end

function a = fillA(P,name,code,res,blind)
m = metricsOf(P,res.out.e);
a = struct('name',name,'code',code,'p',res.p,'M',res.M,'whole',m.snrOut, ...
           'ss',m.snrOutSS,'imp',m.snrOutSS-m.snrInSS,'conv',convTime(P,res.out.e), ...
           'cpu',res.out.t,'score',scoreOf(P,res.out.e,blind));
end

function s = paramStr(code,p)
if strcmp(code,'RLS')
    s = sprintf('lambda = %.6g (window %.0f)',p,1/(1-p));
else
    s = sprintf('mu = %.4g',p);
end
end

function L = decisionSingle(name,code,res,opt,bound,snrOut)
L = {sprintf('DECISION  (algorithm chosen by you: %s)',name)};
if ~isempty(res.pg)
    s = res.snr;  pgx = res.pg;
    L{end+1} = sprintf('Parameter: %s, best of %d trials (SNR out %.1f dB; worst trial %.1f dB).', ...
                       paramStr(code,res.p),numel(s),s(res.ib),min(s));
    switch code
        case 'RLS'
            L{end+1} = 'Why: a short window tracks changes but is noisy; a long window is accurate on a static path. This value was the best compromise for this file.';
        case 'FS'
            L{end+1} = 'Why: the step starts at 0.5 (fast learning) and decays to this final value; smaller = cleaner but slower to settle.';
        otherwise
            L{end+1} = 'Why: a larger step converges faster but leaves a noisier output; a smaller step is cleaner but slower. This value balanced the two best.';
    end
    if res.ib == 1 || res.ib == numel(pgx)
        L{end+1} = 'Note: the best value sits at the edge of the range tried; a further extension may help slightly.';
    end
else
    L{end+1} = sprintf('Parameter: %s (set manually, not tuned).',paramStr(code,res.p));
end
if ~isempty(res.Mlist)
    L{end+1} = sprintf('Filter length: M = %d selected. SNR out for each length tried: %s.',res.M,mList(res));
    L{end+1} = 'Why: taps beyond the length of the noise path only add noise; too few taps cannot model the path.';
end
if opt.tune || opt.sweepM
    L{end+1} = selNote(opt.blind);
end
if ~isnan(bound)
    L{end+1} = sprintf('Offline least-squares limit for a static path: %.1f dB; achieved %.1f dB (gap %.1f dB).',bound,snrOut,bound-snrOut);
end
end

function L = decisionAuto(A,win,bound,blind,rw,chg)
w = A(win);
L = {'DECISION  (automatic selection)'};
L{end+1} = sprintf('Chosen: %s, %s, M = %d taps',w.name,paramStr(w.code,w.p),w.M);
L{end+1} = 'Why this one:';
others = setdiff(1:numel(A),win);
L{end+1} = sprintf('  - Best result: %.1f dB SNR out over the whole file (%s).',w.whole,othersList(A,others,'whole'));
L{end+1} = sprintf('  - Steady-state SNR out %.1f dB, converges in %.1f ms, CPU %.1f s.',w.ss,w.conv,w.cpu);
if ~isnan(bound)
    L{end+1} = sprintf('  - Offline least-squares limit for a static path is %.1f dB: this result is %.1f dB below it.',bound,bound-w.whole);
end
if chg
    L{end+1} = '  - Path changes mid-file, so the tuner favoured a shorter memory that can track the change.';
end
L{end+1} = 'Why not the others:';
for i = others
    L{end+1} = sprintf('  - %s: %.1f dB lower, converges in %.1f ms (%s)',A(i).name,w.whole-A(i).whole,A(i).conv,whyNot(A(i).code));
end
if ~isempty(rw.Mlist)
    L{end+1} = sprintf('Filter length: M = %d selected. SNR out for each length tried: %s.',rw.M,mList(rw));
end
for i = others
    if A(i).whole >= w.whole-1.0 && A(i).cpu <= 0.5*w.cpu
        L{end+1} = sprintf('Note: %s is within %.1f dB and uses %.1fx less CPU; pick it if speed matters more than the last dB.',A(i).name,w.whole-A(i).whole,w.cpu/max(A(i).cpu,1e-3));
    end
end
L{end+1} = selNote(blind);
end

function s = othersList(A,others,fld)
parts = cell(1,numel(others));
for k = 1:numel(others), parts{k} = sprintf('%s %.1f',A(others(k)).name,A(others(k)).(fld)); end
s = ['others: ' strjoin(parts,', ')];
end

function s = whyNot(code)
switch code
    case 'LMS',  s = 'one fixed step must trade speed against noise';
    case 'NLMS', s = 'one fixed step must trade speed against noise';
    case 'FS',   s = 'good, but its decaying step cannot match the cleaner RLS estimate';
    case 'RLS',  s = 'more computation per sample (order M^2)';
    otherwise,   s = '';
end
end

function s = mList(res)
parts = {};
for k = 1:numel(res.Mlist)
    if ~isnan(res.Msnr(k)), parts{end+1} = sprintf('%d: %.1f',res.Mlist(k),res.Msnr(k)); end %#ok<AGROW>
end
s = strjoin(parts,', ');
end

function s = selNote(blind)
if blind
    s = 'Selection rule: lowest output power (blind, needs no clean signal, so it works on real recordings). Reported SNRs use the known clean signal.';
else
    s = 'Selection rule: highest SNR using the known clean signal (simulation only).';
end
end

function plotTune(ax,algo,pg,sc,ib,col)
if strcmp(algo,'RLS')
    xv = 1./(1-pg);  xl = 'Window 1/(1-lambda)  (samples)';
else
    xv = pg;         xl = 'Step size mu';
end
cla(ax);
semilogx(ax,xv,sc,'-o','LineWidth',1.4); hold(ax,'on');
semilogx(ax,xv(ib),sc(ib),'p','MarkerSize',15,'MarkerFaceColor',col,'Color',col); hold(ax,'off');
xlabel(ax,xl); ylabel(ax,'Whole-file SNR out (dB)'); grid(ax,'on');
legend(ax,'Trials','Chosen','Location','best');
end

function m = metricsOf(P,e)
N = P.N;  i2 = floor(N/2)+1:N;  s = P.s;  d = P.d;
m.snrIn    = snrdb(s,d-s);              m.snrOut   = snrdb(s,e-s);
m.snrInSS  = snrdb(s(i2),d(i2)-s(i2));  m.snrOutSS = snrdb(s(i2),e(i2)-s(i2));
end

function r = snrdb(s,noise)
r = 10*log10(sum(s.^2)/sum(noise.^2));
end

function tc = convTime(P,e)
% time (ms) for the residual noise to reach 90% of its final reduction
wl  = max(round(0.005*P.fs),8);
nv  = movmean(P.v.^2,wl) + eps;
nr  = movmean((e-P.s).^2,wl) + eps;
red = 10*log10(nr./nv);
n4  = floor(numel(red)/4);
fin = mean(red(end-n4:end));
k   = find(red <= 0.9*fin,1);
if isempty(k), tc = NaN; else, tc = 1000*k/P.fs; end
end

function e = offlineLS(x,d,M)
% batch least-squares (Wiener) solution over the whole file: static-path limit
N = numel(x);  r = zeros(M,1);  q = zeros(M,1);
for l = 0:M-1
    r(l+1) = sum(x(1+l:N).*x(1:N-l));
    q(l+1) = sum(d(1+l:N).*x(1:N-l));
end
w = toeplitz(r)\q;
e = d - filter(w,1,x);
end

function v = padTo(h,M)
h = h(:);
if numel(h) >= M, v = h(1:M); else, v = [h; zeros(M-numel(h),1)]; end
end

function plotEnv(ax,t,v,col)
% fast min/max envelope plot (keeps long files responsive)
N = numel(v);  nb = min(1500,floor(N/2));
if nb < 10, plot(ax,t,v,'Color',col); return; end
k  = floor(N/nb);  n2 = k*nb;
V  = reshape(v(1:n2),k,nb);  Tm = t(1:k:n2).';
xx = [Tm; Tm];  yy = [min(V,[],1); max(V,[],1)];
plot(ax,xx(:),yy(:),'Color',col,'LineWidth',0.6);
end
