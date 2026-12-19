#property strict
#property version "1.12"
#property description "FractalABC: BE at 1R, TP2 at 2R, monthly profit limit"
#include <Trade/Trade.mqh>
#ifndef FRACTAL_TYPES_MQH
#define FRACTAL_TYPES_MQH
struct FArea
  {
   double top,bottom;
   int direction,kind,tf;
   datetime born,left;
   bool consumed,mitigated,touchMarked;
   datetime mitigatedAt;
  };
struct FSetup
  {
   int id,firstHour,secondHour,thirdHour,deadlineHour;
   int cycle,bias,count,tradeDir;
   int areasBuilt,tapsSeen,cisdSeen;
   bool firstComplete,secondComplete,active;
   datetime firstEnd,secondEnd,thirdStart,sessionEnd,touchTime,entryTime,rejectionTime;
   double firstHigh,firstLow,secondClose,midpoint,thirdOpen;
   double priorFirstHigh,priorFirstLow;
   int priorFirstCycle;
   bool usingPriorFirst;
   double lastHigh,lastLow,bosLevel,cisdLevel,excursionExtreme,rejectionExtreme;
   datetime lastHighTime,lastLowTime,bosTime,cisdTime,legStart;
   bool bosConsumed,oppositeRun,excursionSeen,rejected,cisdReady;
   double candidateClose;
   datetime candidateTime;
   datetime preTapAt,preTapCandidateTime;
   double preTapCandidate,preTapPreviousClose;
   int preTapGapMinutes;
   bool preTapArmed;
   string preTapReason;
   string route,status;
   double entry,originalSL,activeSL,tp2;
   bool recovery,managed;
   bool signalBuy,signalSell,tp2Event,stopEvent,beEvent,deadlineEvent;
  };
void FInitSetup(FSetup &s,const int id)
  {
   s.id=id;s.firstHour=(id==0?10:id==1?14:18);
   s.secondHour=(id==0?14:id==1?18:22);
   s.thirdHour=(id==0?18:id==1?22:2);
   s.deadlineHour=(id==0?22:id==1?2:6);
   s.cycle=0;s.bias=0;s.count=0;s.tradeDir=0;
   s.areasBuilt=0;s.tapsSeen=0;s.cisdSeen=0;
   s.firstComplete=false;s.secondComplete=false;s.active=false;
   s.firstEnd=0;s.secondEnd=0;s.thirdStart=0;s.sessionEnd=0;s.touchTime=0;s.entryTime=0;s.rejectionTime=0;
   s.firstHigh=-DBL_MAX;s.firstLow=DBL_MAX;s.secondClose=0;s.midpoint=0;s.thirdOpen=0;
   s.priorFirstHigh=0;s.priorFirstLow=0;s.priorFirstCycle=0;s.usingPriorFirst=false;
   s.lastHigh=0;s.lastLow=0;s.bosLevel=0;s.cisdLevel=0;
   s.lastHighTime=0;s.lastLowTime=0;s.bosTime=0;s.cisdTime=0;s.legStart=0;
   s.bosConsumed=false;s.oppositeRun=false;s.excursionSeen=false;s.rejected=false;s.cisdReady=false;
   s.candidateClose=0;s.candidateTime=0;s.route="";s.status="Waiting for first session";
   s.preTapAt=0;s.preTapCandidateTime=0;s.preTapCandidate=0;s.preTapPreviousClose=0;
   s.preTapGapMinutes=0;s.preTapArmed=false;s.preTapReason="";
   s.entry=0;s.originalSL=0;s.activeSL=0;s.tp2=0;
   s.recovery=false;s.managed=false;
   s.signalBuy=false;s.signalSell=false;s.tp2Event=false;
   s.stopEvent=false;s.beEvent=false;s.deadlineEvent=false;
  }
#endif

#ifndef FRACTAL_SESSIONS_MQH
#define FRACTAL_SESSIONS_MQH
datetime FUTCDate(const int year,const int month,const int day,const int hour)
  {
   MqlDateTime d;ZeroMemory(d);d.year=year;d.mon=month;d.day=day;d.hour=hour;
   return StructToTime(d);
  }
int FNthSunday(const int year,const int month,const int ordinal)
  {
   MqlDateTime d;TimeToStruct(FUTCDate(year,month,1,0),d);
   return 1+((7-d.day_of_week)%7)+7*(ordinal-1);
  }
// Vantage keeps server midnight aligned with 17:00 New York, so its server
// clock is always seven hours ahead of New York civil time.
int FBrokerOffset(const datetime serverTime,const int overrideHours)
  {
   if(overrideHours!=99) return overrideHours;
   MqlDateTime d;TimeToStruct(serverTime-7*3600,d);
   int spring=FNthSunday(d.year,3,2),autumn=FNthSunday(d.year,11,1);
   if(d.mon<3 || d.mon>11) return 2;
   if(d.mon>3 && d.mon<11) return 3;
   if(d.mon==3) return (d.day>spring || (d.day==spring && d.hour>=2))?3:2;
   return (d.day<autumn || (d.day==autumn && d.hour<2))?3:2;
  }
int FNYOffset(const datetime utc)
  {
   MqlDateTime d;TimeToStruct(utc,d);
   datetime spring=FUTCDate(d.year,3,FNthSunday(d.year,3,2),7);
   datetime autumn=FUTCDate(d.year,11,FNthSunday(d.year,11,1),6);
   return (utc>=spring && utc<autumn)?-4:-5;
  }
datetime FNewYork(const datetime serverTime,const int brokerOffset)
  {
   if(brokerOffset==99) return serverTime-7*3600;
   datetime utc=serverTime-FBrokerOffset(serverTime,brokerOffset)*3600;
   return utc+FNYOffset(utc)*3600;
  }
int FHour(const datetime t,const int offset)
  { MqlDateTime d;TimeToStruct(FNewYork(t,offset),d);return d.hour; }
int FMinute(const datetime t,const int offset)
  { MqlDateTime d;TimeToStruct(FNewYork(t,offset),d);return d.min; }
int FDayKey(const datetime t,const int offset)
  { MqlDateTime d;TimeToStruct(FNewYork(t,offset),d);return d.year*10000+d.mon*100+d.day; }
bool FInWindow(const int hour,const int start,const int finish)
  { if(start<finish) return hour>=start && hour<finish;return hour>=start || hour<finish; }
int FCycleKey(const datetime t,const int firstHour,const int offset);
datetime FNYDeadlineServer(const datetime startServer,const int deadlineHour,const int brokerOffset)
  {
   datetime nyStart=FNewYork(startServer,brokerOffset);
   MqlDateTime d;TimeToStruct(nyStart,d);
   datetime localDeadline=FUTCDate(d.year,d.mon,d.day,deadlineHour);
   if(localDeadline<=nyStart) localDeadline+=86400;
   if(brokerOffset==99) return localDeadline+7*3600;
   datetime utc=localDeadline+5*3600;
   utc=localDeadline-FNYOffset(utc)*3600;
   datetime tentative=utc+2*3600;
   return utc+FBrokerOffset(tentative,brokerOffset)*3600;
  }
void FSessionStep(FSetup &s,const MqlRates &b,const int offset)
  {
   s.signalBuy=false;s.signalSell=false;s.tp2Event=false;
   s.stopEvent=false;s.beEvent=false;s.deadlineEvent=false;
   int h=FHour(b.time,offset);
   bool first=FInWindow(h,s.firstHour,s.secondHour);
   bool second=FInWindow(h,s.secondHour,s.thirdHour);
   bool third=FInWindow(h,s.thirdHour,s.deadlineHour);
   int cycle=FCycleKey(b.time,s.firstHour,offset);
   if(s.cycle!=cycle)
     {
      // Keep the latest completed B1 range for bias only when a later B1 is absent.
      if(s.id==1 && s.firstComplete && s.firstEnd>0 &&
         s.firstHigh> -DBL_MAX && s.firstLow<DBL_MAX)
        { s.priorFirstHigh=s.firstHigh;s.priorFirstLow=s.firstLow;s.priorFirstCycle=s.cycle; }
      s.cycle=cycle;s.firstHigh=-DBL_MAX;s.firstLow=DBL_MAX;s.firstComplete=false;
      s.secondComplete=false;s.usingPriorFirst=false;s.bias=0;s.active=false;
      s.firstEnd=0;s.secondEnd=0;s.secondClose=0;s.midpoint=0;
      s.thirdStart=0;s.thirdOpen=0;s.sessionEnd=0;
      s.touchTime=0;s.rejectionTime=0;s.cisdReady=false;s.rejected=false;
      s.areasBuilt=0;s.tapsSeen=0;s.cisdSeen=0;
      s.status="Waiting for first session";
     }
   // The first tradable bar may follow a broker maintenance break.
   if(first && !s.firstComplete)
     { s.firstHigh=b.high;s.firstLow=b.low;s.firstComplete=true;s.status="First session"; }
   if(first && s.firstComplete)
     { s.firstHigh=MathMax(s.firstHigh,b.high);s.firstLow=MathMin(s.firstLow,b.low);s.firstEnd=b.time+300; }
   if(second && s.secondEnd==0)
     {
      // Gold has a scheduled daily trading pause near the New York session
      // boundary. The last tradable M5 candle need not end at this bar.
      s.usingPriorFirst=s.id==1 && !s.firstComplete && s.firstEnd==0 &&
                        s.priorFirstCycle>0 && s.priorFirstCycle<s.cycle;
      if(s.usingPriorFirst)
        { s.firstHigh=s.priorFirstHigh;s.firstLow=s.priorFirstLow; }
      s.secondComplete=(s.firstComplete && s.firstEnd>0) || s.usingPriorFirst;
      s.status="Second session";
     }
   if(second && s.secondComplete)
     { s.secondClose=b.close;s.secondEnd=b.time+300; }
   if(third && s.thirdStart==0)
     { s.active=s.secondComplete && s.secondEnd>0;s.midpoint=(s.firstHigh+s.firstLow)/2.0;
       s.bias=s.active?(s.secondClose>s.midpoint?1:s.secondClose<s.midpoint?-1:0):0;
       s.thirdStart=b.time;s.thirdOpen=b.open;
       s.sessionEnd=FNYDeadlineServer(b.time,s.deadlineHour,offset);
       s.count=0;s.touchTime=0;s.cisdReady=false;s.rejected=false;
       s.status=s.bias==0?"No trade / incomplete session":
                s.usingPriorFirst?"Waiting for eligible area | prior B1 bias":"Waiting for eligible area"; }
   if(!third) s.active=false;
  }
#endif

#ifndef FRACTAL_AREAS_MQH
#define FRACTAL_AREAS_MQH
double FRangeHigh(const MqlRates &bars[],const int start,const int end)
  { double v=-DBL_MAX;for(int i=start;i<=end;i++) v=MathMax(v,bars[i].high);return v; }
double FRangeLow(const MqlRates &bars[],const int start,const int end)
  { double v=DBL_MAX;for(int i=start;i<=end;i++) v=MathMin(v,bars[i].low);return v; }
int FCycleKey(const datetime t,const int firstHour,const int offset)
  {
   datetime ny=FNewYork(t,offset);
   MqlDateTime d;TimeToStruct(ny,d);
   if(d.hour<firstHour) ny-=86400;
   TimeToStruct(ny,d);return d.year*10000+d.mon*100+d.day;
  }
void FAddArea(FArea &areas[][150],const int setup,const int maxAreas,int &count,
              const double top,const double bottom,const int dir,const int kind,const int tf,
              const datetime born,const datetime left)
  {
   if(count>=maxAreas)
     { for(int j=1;j<count;j++) areas[setup][j-1]=areas[setup][j];count--; }
   FArea a;a.top=top;a.bottom=bottom;a.direction=dir;a.kind=kind;a.tf=tf;
   a.born=born;a.left=left;a.consumed=false;a.mitigated=false;a.touchMarked=false;a.mitigatedAt=0;
   areas[setup][count]=a;count++;
  }
bool FAreaMatches(const FArea &a,const FSetup &s)
  {
   if(s.bias==0) return false;
   // V8: all area types must be wholly on the bias side of session 3's open.
   if(a.direction!=s.bias) return false;
   return s.bias==1?a.top<s.thirdOpen:a.bottom>s.thirdOpen;
  }
void FUpdateAreas(FSetup &s,FArea &areas[][150],int &count,const MqlRates &bars[],
                  const int i,const int total,const int swing,const int minGap,
                  const int maxAreas,const int lifetime,const int offset)
  {
   datetime closeTime=bars[i].time+300;
   for(int z=0;z<2;z++)
     {
      int tf=(z==0?15:60),step=tf/5;
      if((long)closeTime%(tf*60)!=0 || i<(swing*2+3)*step) continue;
      int begin=i-step+1,oldBegin=i-3*step+1;
      if(FCycleKey(bars[begin].time,s.firstHour,offset)!=s.cycle ||
         FCycleKey(bars[oldBegin].time,s.firstHour,offset)!=s.cycle) continue;
      int nyHour=FHour(closeTime,offset);
      double hi=FRangeHigh(bars,begin,i),lo=FRangeLow(bars,begin,i);
      double oldHi=FRangeHigh(bars,oldBegin,oldBegin+step-1);
      double oldLo=FRangeLow(bars,oldBegin,oldBegin+step-1);
      // A closed three-candle FVG may form through the first hour of session 3.
      bool gapWindow=FInWindow(nyHour,s.firstHour,(s.thirdHour+1)%24) ||
                     (nyHour==(s.thirdHour+1)%24 && FMinute(closeTime,offset)==0);
      if(gapWindow)
        {
         int dir=(lo-oldHi>=minGap*_Point?1:oldLo-hi>=minGap*_Point?-1:0);
         if(dir!=0)
           { FAddArea(areas,s.id,maxAreas,count,dir==1?lo:oldLo,dir==1?oldHi:hi,
                      dir,0,tf,closeTime,bars[oldBegin].time);s.areasBuilt++; }
        }
      // Confirm a strength-N high/low pivot only after N later HTF candles close.
      int pivotEnd=i-swing*step,pivotBegin=pivotEnd-step+1;
      if(pivotBegin<0 || FCycleKey(bars[pivotBegin].time,s.firstHour,offset)!=s.cycle) continue;
      bool liquidityWindow=FInWindow(nyHour,s.firstHour,s.thirdHour) ||
                           (nyHour==s.thirdHour && FMinute(closeTime,offset)==0);
      if(!liquidityWindow) continue;
      double ph=FRangeHigh(bars,pivotBegin,pivotEnd),pl=FRangeLow(bars,pivotBegin,pivotEnd);
      bool highPivot=true,lowPivot=true;
      for(int j=1;j<=swing;j++)
        {
         if(FRangeHigh(bars,pivotBegin-j*step,pivotEnd-j*step)>=ph ||
            FRangeHigh(bars,pivotBegin+j*step,pivotEnd+j*step)>ph) highPivot=false;
         if(FRangeLow(bars,pivotBegin-j*step,pivotEnd-j*step)<=pl ||
            FRangeLow(bars,pivotBegin+j*step,pivotEnd+j*step)<pl) lowPivot=false;
        }
      if(highPivot) { FAddArea(areas,s.id,maxAreas,count,ph,ph,-1,1,tf,closeTime,bars[pivotBegin].time);s.areasBuilt++; }
      if(lowPivot) { FAddArea(areas,s.id,maxAreas,count,pl,pl,1,1,tf,closeTime,bars[pivotBegin].time);s.areasBuilt++; }
     }
   // Retire old or broken areas. First FVG tap is permanently mitigated.
   for(int j=count-1;j>=0;j--)
     {
      FArea a=areas[s.id][j];
      bool old=FCycleKey(a.born,s.firstHour,offset)!=FCycleKey(bars[i].time,s.firstHour,offset)
               || closeTime-a.born>lifetime*3600;
      bool broken=a.kind==0 && (a.direction==1?bars[i].close<a.bottom:bars[i].close>a.top);
      if(old || broken)
        { for(int q=j+1;q<count;q++) areas[s.id][q-1]=areas[s.id][q];count--;continue; }
      if(a.kind==0 && !a.mitigated && bars[i].time>=a.born)
        {
         bool tap=a.direction==1?(bars[i].low<=a.top && bars[i].high>=a.bottom):
                                  (bars[i].high>=a.bottom && bars[i].low<=a.top);
         if(tap) { areas[s.id][j].mitigated=true;areas[s.id][j].mitigatedAt=bars[i].time; }
        }
     }
  }
#endif

#ifndef FRACTAL_SIGNALS_MQH
#define FRACTAL_SIGNALS_MQH
bool FPivotHigh5(const MqlRates &bars[],const int i,const int swing)
  {
   int p=i-swing;if(p-swing<0) return false;
   for(int j=1;j<=swing;j++)
      if(bars[p-j].high>=bars[p].high || bars[p+j].high>bars[p].high) return false;
   return true;
  }
bool FPivotLow5(const MqlRates &bars[],const int i,const int swing)
  {
   int p=i-swing;if(p-swing<0) return false;
   for(int j=1;j<=swing;j++)
      if(bars[p-j].low<=bars[p].low || bars[p+j].low<bars[p].low) return false;
   return true;
  }
void FResetPending(FSetup &s)
  {
   s.touchTime=0;s.rejectionTime=0;s.cisdLevel=0;s.cisdTime=0;
   s.cisdReady=false;s.rejected=false;s.oppositeRun=false;s.excursionSeen=false;
   s.legStart=0;s.excursionExtreme=0;s.rejectionExtreme=0;
   s.candidateClose=0;s.candidateTime=0;
  }
void FSignalStep(FSetup &s,FArea &areas[][150],int &count,const MqlRates &bars[],
                 const int i,const int total,const int swing,const int offset)
  {
   const MqlRates b=bars[i];
   bool mayEnter=s.active && s.bias!=0 && b.time+300<s.sessionEnd &&
                 s.count<1 && s.tradeDir==0 &&
                 !s.stopEvent && !s.beEvent && !s.tp2Event;
   bool hit=false;string hitRoute="";bool hitFVG=false;
   for(int j=count-1;j>=0;j--)
     {
      FArea a=areas[s.id][j];
      bool touched=a.kind==0?(a.direction==1?b.low<=a.top && b.high>=a.bottom:
                                               b.high>=a.bottom && b.low<=a.top):
                              (a.direction==1?b.low<a.bottom:b.high>a.top);
      bool fresh=b.time>=a.born && (a.kind==0?a.mitigatedAt==b.time:!a.consumed);
      if(mayEnter && fresh && touched && FAreaMatches(a,s))
        {
         hit=true;hitFVG=hitFVG || a.kind==0;
         hitRoute=(a.tf==60?"1H ":"15M ")+(a.kind==0?"FVG":a.direction==1?"SSL":"BSL");
        }
      if(a.kind==1 && b.time>=a.born && touched) areas[s.id][j].consumed=true;
     }
   if(!mayEnter) FResetPending(s);
   else
     {
      if(hit) s.tapsSeen++;
      if(hit && s.touchTime==0)
        {
         FResetPending(s);s.touchTime=b.time;s.route=hitRoute;
         s.rejectionExtreme=s.bias==1?b.low:b.high;
         s.preTapAt=0;s.preTapArmed=false;s.preTapReason="";
         // Search the uninterrupted opposite-colour approach before the tap.
         if(hitFVG)
           {
            bool adverse=s.bias==1?b.close<b.open:b.close>b.open;
            double extreme=s.rejectionExtreme;
            double closeExtreme=0;
            bool haveCloseExtreme=false;
            s.preTapAt=b.time;s.preTapArmed=false;s.preTapReason="NO REFERENCE IN CYCLE";
            s.preTapCandidate=0;s.preTapCandidateTime=0;
            s.preTapPreviousClose=i>0?bars[i-1].close:0;
            s.preTapGapMinutes=0;
            for(int back=1;back<=MathMin(i,1499);back++)
              {
               int q=i-back;
               if(FCycleKey(bars[q].time,s.firstHour,offset)!=s.cycle) break;
               s.preTapGapMinutes=MathMax(s.preTapGapMinutes,(int)((bars[q+1].time-bars[q].time)/60));
               bool directional=s.bias==1?bars[q].close>bars[q].open:bars[q].close<bars[q].open;
               if(directional)
                 {
                  s.preTapCandidate=bars[q].close;s.preTapCandidateTime=bars[q].time;
                  bool intact=!haveCloseExtreme || (s.bias==1?closeExtreme<=bars[q].close:closeExtreme>=bars[q].close);
                  bool priorIntact=s.bias==1?bars[i-1].close<=bars[q].close:bars[i-1].close>=bars[q].close;
                  s.preTapReason=!adverse?"NO ADVERSE CANDLE":!intact?"REFERENCE ALREADY BROKEN":
                                  !priorIntact?"PREVIOUS CLOSE ALREADY BROKE LEVEL":"ARMED";
                  if(adverse && intact && priorIntact)
                    { s.cisdLevel=bars[q].close;s.cisdTime=bars[q].time;s.cisdReady=true;
                      s.oppositeRun=true;s.excursionSeen=true;s.legStart=bars[q+1].time;
                      s.excursionExtreme=extreme;s.rejectionExtreme=extreme;
                      s.candidateClose=bars[q].close;s.candidateTime=bars[q].time;
                      s.preTapArmed=true;s.status="Pre-tap CISD armed: waiting rejection"; }
                  break;
                 }
               adverse=adverse || (s.bias==1?bars[q].close<bars[q].open:bars[q].close>bars[q].open);
               extreme=s.bias==1?MathMin(extreme,bars[q].low):MathMax(extreme,bars[q].high);
               closeExtreme=haveCloseExtreme?(s.bias==1?MathMax(closeExtreme,bars[q].close):MathMin(closeExtreme,bars[q].close)):bars[q].close;
               haveCloseExtreme=true;
              }
           }
         s.bosLevel=s.bias==1?s.lastHigh:s.lastLow;
         s.bosTime=s.bias==1?s.lastHighTime:s.lastLowTime;
         if(s.bosTime<s.thirdStart || s.bosLevel==0 || i==0 ||
            (s.bias==1?bars[i-1].close>s.bosLevel:bars[i-1].close<s.bosLevel))
           { s.bosLevel=0;s.bosTime=0; }
         s.bosConsumed=false;
         s.status=s.preTapArmed?"Pre-tap CISD armed: waiting rejection":"Area touched: waiting rejection";
        }
      else if(hit && s.touchTime!=0) s.route=hitRoute;
      if(s.touchTime!=0)
        {
         s.rejectionExtreme=s.bias==1?MathMin(s.rejectionExtreme,b.low):MathMax(s.rejectionExtreme,b.high);
         bool rejection=s.bias==1?b.close>b.open:b.close<b.open;
         bool adverse=s.bias==1?b.close<b.open:b.close>b.open;
         double wick=s.bias==1?b.low:b.high;
         if(adverse && !s.oppositeRun) { s.oppositeRun=true;s.legStart=b.time; }
         if(s.oppositeRun)
           {
            bool extends=!s.excursionSeen || (s.bias==1?wick<s.excursionExtreme:wick>s.excursionExtreme);
            if(extends)
              {
               // A pre-tap reference stays frozen through the tap candle.
               if(!s.excursionSeen || (s.legStart==b.time &&
                                      !(s.preTapArmed && b.time==s.touchTime)))
                 {
                  s.cisdLevel=s.candidateClose;s.cisdTime=s.candidateTime;
                  s.cisdReady=s.candidateTime>s.touchTime && s.candidateTime<s.legStart;
                  s.rejected=false;s.rejectionTime=0;
                 }
               s.excursionSeen=true;s.excursionExtreme=wick;
              }
           }
         if(rejection)
           {
            s.oppositeRun=false;
            if(s.excursionSeen && !s.rejected)
              { s.rejected=true;s.rejectionTime=b.time;s.status="Rejection: waiting CISD or BOS"; }
           }
         if(s.excursionSeen && !adverse)
            s.excursionExtreme=s.bias==1?MathMin(s.excursionExtreme,wick):MathMax(s.excursionExtreme,wick);
         // A pivot may confirm after the tap, provided its source candle is
         // within session 3 and no later than the first rejection.
         bool newPivot=s.bias==1?FPivotHigh5(bars,i,swing):FPivotLow5(bars,i,swing);
         datetime pivotTime=bars[i-swing].time;
         if(newPivot && pivotTime>=s.thirdStart &&
            (hit || s.rejectionTime==0 || pivotTime<=s.rejectionTime) &&
            i>0 && (s.bias==1?bars[i-1].close<=bars[i-swing].high:
                              bars[i-1].close>=bars[i-swing].low) &&
            pivotTime>s.bosTime)
           {
            s.bosLevel=s.bias==1?bars[i-swing].high:bars[i-swing].low;
            s.bosTime=pivotTime;s.bosConsumed=false;
           }
         bool cisd=rejection && s.rejected && s.cisdReady && s.cisdTime<b.time &&
                   (s.bias==1?b.close>s.cisdLevel && bars[i-1].close<=s.cisdLevel:
                              b.close<s.cisdLevel && bars[i-1].close>=s.cisdLevel);
         if(cisd) s.cisdSeen++;
         bool bosCross=!s.bosConsumed && s.bosLevel!=0 &&
                  (s.bias==1?b.close>s.bosLevel && bars[i-1].close<=s.bosLevel:
                             b.close<s.bosLevel && bars[i-1].close>=s.bosLevel);
         bool bos=rejection && bosCross;
         if(bosCross) s.bosConsumed=true;
         if(cisd || bos)
           {
            double risk=(b.close-s.rejectionExtreme)*s.bias;
            if(risk>=_Point)
              {
               s.tradeDir=s.bias;s.entry=b.close;s.originalSL=s.rejectionExtreme;s.activeSL=s.originalSL;
               s.tp2=s.entry+s.bias*risk*2.0;
               s.entryTime=b.time;s.recovery=false;s.managed=false;s.count++;
               s.signalBuy=s.bias==1;s.signalSell=s.bias==-1;
               s.status=cisd && bos?"CISD + BOS entry":cisd?"CISD entry":"BOS entry";
               FResetPending(s);
              }
           }
         if(rejection && b.time>s.touchTime)
           { s.candidateClose=b.close;s.candidateTime=b.time; }
        }
     }
   // Pivot information becomes available only after this bar's signal test.
   if(FPivotHigh5(bars,i,swing)) { s.lastHigh=bars[i-swing].high;s.lastHighTime=bars[i-swing].time; }
   if(FPivotLow5(bars,i,swing)) { s.lastLow=bars[i-swing].low;s.lastLowTime=bars[i-swing].time; }
   if(s.lastHigh!=0 && b.close>s.lastHigh) { s.lastHigh=0;s.lastHighTime=0; }
   if(s.lastLow!=0 && b.close<s.lastLow) { s.lastLow=0;s.lastLowTime=0; }
  }
#endif

#ifndef FRACTAL_TRADES_MQH
#define FRACTAL_TRADES_MQH
void FTradeStep(FSetup &s,const MqlRates &b)
  {
   if(s.tradeDir==0 || b.time<=s.entryTime) return;
   double be=s.entry+(s.entry-s.originalSL);
   bool stop=s.tradeDir==1?b.low<=s.activeSL:b.high>=s.activeSL;
   if(stop)
     {
      s.beEvent=s.activeSL==s.entry;
      s.stopEvent=!s.beEvent;s.tradeDir=0;
      s.status=s.beEvent?"Breakeven exit":"Original SL hit";
      return;
     }
   if(!s.managed && (s.tradeDir==1?b.high>=be:b.low<=be))
     { s.managed=true;s.activeSL=s.entry;s.status="1R / SL moved to entry"; }
   if(s.tradeDir==1?b.high>=s.tp2:b.low<=s.tp2)
     { s.tp2Event=true;s.tradeDir=0;s.status="TP2 exit";return; }
  }
#endif

#ifndef FRACTAL_DISPLAY_MQH
#define FRACTAL_DISPLAY_MQH
bool FMonthlyRefresh(const bool force=false);
bool FMonthlyEntryBlocked();
string FMonthlyDashboard();
string FPrefix()
  { return MQLInfoInteger(MQL_PROGRAM_TYPE)==PROGRAM_EXPERT?"FractalABC_EA_":"FractalABC_IND_"; }
string FSetupName(const int id) { return id==0?"A":id==1?"B":"C"; }
void FDeleteObjects()
  {
   for(int i=ObjectsTotal(0,0,-1)-1;i>=0;i--)
     {
      string name=ObjectName(0,i,0,-1);
      if(StringFind(name,FPrefix())==0) ObjectDelete(0,name);
     }
  }
void FLine(const string name,const datetime from,const datetime to,const double price,
           const color clr,const ENUM_LINE_STYLE style)
  {
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_TREND,0,from,price,to,price);
   ObjectMove(0,name,0,from,price);ObjectMove(0,name,1,to,price);
   ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_STYLE,style);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,1);
  }
void FText(const string name,const datetime at,const double price,const string textValue,const color clr)
  {
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_TEXT,0,at,price);
   ObjectMove(0,name,0,at,price);
   ObjectSetString(0,name,OBJPROP_TEXT,textValue);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,8);
  }
void FDrawState(FSetup &s,FArea &areas[][150],const int count,const bool showAreas,
                const bool showLevels,const bool showEvents,const bool showPreTapAudit,const bool alerts)
  {
   string setup=FSetupName(s.id);
   if(s.thirdStart>0)
     {
      string marker=FPrefix()+setup+"_session_"+IntegerToString((long)s.thirdStart);
      if(ObjectFind(0,marker)<0) ObjectCreate(0,marker,OBJ_VLINE,0,s.thirdStart,0);
      ObjectSetInteger(0,marker,OBJPROP_COLOR,clrSlateGray);
      ObjectSetInteger(0,marker,OBJPROP_STYLE,STYLE_DOT);
      ObjectSetString(0,marker,OBJPROP_TOOLTIP,setup+"3 New York session open");
      if(s.active) FLine(marker+"_midpoint",s.thirdStart,s.sessionEnd,s.midpoint,clrGold,STYLE_DOT);
     }
   if(showAreas)
      for(int j=0;j<count;j++)
        {
         FArea a=areas[s.id][j];
         if(a.consumed || a.mitigated || !FAreaMatches(a,s)) continue;
         string name=FPrefix()+setup+"_area_"+IntegerToString((long)a.born)+"_"+IntegerToString(j);
         color clr=(a.kind==0?a.direction:-a.direction)==1?clrMediumSeaGreen:clrIndianRed;
         FLine(name,a.left,TimeCurrent(),a.top,clr,STYLE_DOT);
         if(a.kind==0) FLine(name+"_bottom",a.left,TimeCurrent(),a.bottom,clr,STYLE_DOT);
        }
   if(showPreTapAudit && s.preTapAt>0)
     {
      string auditName=FPrefix()+setup+"_pretap_"+IntegerToString((long)s.preTapAt);
      double tagPrice=s.preTapCandidate;
      if(tagPrice<=0) tagPrice=s.thirdOpen;
      FText(auditName,s.preTapAt,tagPrice,setup+" PRE-CISD "+
            (s.preTapArmed?DoubleToString(s.preTapCandidate,_Digits):"WAIT"),
            s.preTapArmed?clrBlue:clrSlateGray);
      ObjectSetString(0,auditName,OBJPROP_TOOLTIP,
                      s.preTapReason+" | candidate "+DoubleToString(s.preTapCandidate,_Digits)+
                      " at "+TimeToString(s.preTapCandidateTime,TIME_DATE|TIME_MINUTES)+
                      " | previous close "+DoubleToString(s.preTapPreviousClose,_Digits)+
                      " | largest interval "+IntegerToString(s.preTapGapMinutes)+" min");
     }
   if(s.signalBuy || s.signalSell)
     {
      string key=FPrefix()+setup+"_trade_"+IntegerToString((long)s.entryTime);
      color clr=s.signalBuy?clrLime:clrTomato;
      FText(key+"_signal",s.entryTime,s.entry,setup+(s.signalBuy?" BUY ":" SELL ")+s.route,clr);
      if(showLevels)
        {
         datetime right=s.entryTime+12*300;
         FLine(key+"_entry",s.entryTime,right,s.entry,clrAqua,STYLE_SOLID);
         FLine(key+"_sl",s.entryTime,right,s.originalSL,clrTomato,STYLE_DASH);
         FLine(key+"_tp2",s.entryTime,right,s.tp2,clrLime,STYLE_DASH);
         FText(key+"_entry_tag",right,s.entry,"ENTRY "+DoubleToString(s.entry,_Digits),clrAqua);
         FText(key+"_sl_tag",right,s.originalSL,"SL "+DoubleToString(s.originalSL,_Digits),clrTomato);
         FText(key+"_tp2_tag",right,s.tp2,"TP2 "+DoubleToString(s.tp2,_Digits),clrLime);
        }
      if(alerts) Alert("FractalABC ",setup," ",s.signalBuy?"BUY":"SELL"," ",_Symbol," close ",DoubleToString(s.entry,_Digits));
     }
   if(showEvents && (s.tp2Event || s.stopEvent || s.beEvent || s.deadlineEvent))
     {
      string event=s.tp2Event?"TP2":s.stopEvent?"SL":s.beEvent?"BE":"DEADLINE";
      FText(FPrefix()+setup+"_event_"+IntegerToString((long)TimeCurrent()),TimeCurrent(),s.entry,event,clrGold);
     }
  }
void FDashboard(FSetup &setups[],const int offsetOverride)
  {
   datetime now=TimeCurrent();
   string msg="MMT HUB | FRACTAL V8 A/B/C (M5)\nServer "+
              TimeToString(now,TIME_DATE|TIME_MINUTES)+" | NY "+
              TimeToString(FNewYork(now,offsetOverride),TIME_DATE|TIME_MINUTES)+
              " | UTC+"+IntegerToString(FBrokerOffset(now,offsetOverride))+"\n";
   for(int k=0;k<3;k++)
     {
      FSetup s=setups[k];
      msg+=FSetupName(k)+" | "+(s.bias==1?"BUY":s.bias==-1?"SELL":"WAIT")+
           " | areas "+IntegerToString(s.areasBuilt)+" taps "+IntegerToString(s.tapsSeen)+
           " CISD "+IntegerToString(s.cisdSeen)+" trades "+IntegerToString(s.count)+
           " | "+s.status+"\n";
     }
   msg+=FMonthlyDashboard();
   Comment(msg);
  }
#endif

#ifndef FRACTAL_EXECUTION_MQH
#define FRACTAL_EXECUTION_MQH
CTrade g_trade;
double FTickAligned(const double price,const int direction)
  {
   double tick=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tick<=0) return NormalizeDouble(price,_Digits);
   double units=price/tick;
   return NormalizeDouble((direction<0?MathFloor(units+1e-9):MathCeil(units-1e-9))*tick,_Digits);
  }

double FUSDBudgetInAccount(const double usd)
  {
   string account=AccountInfoString(ACCOUNT_CURRENCY);
   if(account=="USD") return usd;
   for(int i=0;i<SymbolsTotal(false);i++)
     {
      string cross=SymbolName(i,false);
      string base=SymbolInfoString(cross,SYMBOL_CURRENCY_BASE);
      string profit=SymbolInfoString(cross,SYMBOL_CURRENCY_PROFIT);
      if(!((base=="USD" && profit==account)||(base==account && profit=="USD"))) continue;
      if(!SymbolSelect(cross,true)) continue;
      MqlTick tick;if(!SymbolInfoTick(cross,tick)) continue;
      if(base=="USD" && tick.bid>0) return usd*tick.bid;
      if(profit=="USD" && tick.ask>0) return usd/tick.ask;
     }
   Print("Risk conversion unavailable: USD to ",account);
   return 0;
  }

double FMoneyRisk(const ENUM_ORDER_TYPE side,const double volume,const double entry,const double sl)
  {
   double result=0;
   if(!OrderCalcProfit(side,_Symbol,volume,entry,sl,result)) return -1;
   return MathAbs(result);
  }

double FVolumeForRisk(const ENUM_ORDER_TYPE side,const double entry,const double sl,
                      const double budget)
  {
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(vmin<=0 || vmax<vmin || step<=0 || budget<=0) return 0;
   double minRisk=FMoneyRisk(side,vmin,entry,sl);
   if(minRisk<0 || minRisk>budget+1e-8) return 0;
   if(minRisk<=0) return 0;
   double riskPerLot=minRisk/vmin;
   long units=(long)MathFloor((MathMin(vmax,budget/riskPerLot)-vmin)/step+1e-9);
   for(;units>=0;units--)
     {
      double volume=NormalizeDouble(vmin+units*step,8);
      if(FMoneyRisk(side,volume,entry,sl)>budget+1e-8) continue;
      double margin=0;
      if(!OrderCalcMargin(side,_Symbol,volume,entry,margin)) continue;
      if(margin>AccountInfoDouble(ACCOUNT_MARGIN_FREE)) continue;
      return volume;
     }
   return 0;
  }

bool FStopsAllowed(const int dir,const double entry,const double sl,const double tp)
  {
   double tick=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tick<=0) return false;
   MqlTick quote;if(!SymbolInfoTick(_Symbol,quote)) return false;
   double market=dir==1?quote.bid:quote.ask;
   int stopPts=(int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
   double minDist=stopPts*_Point;
   if(dir==1) return sl<entry && tp>entry && market-sl>=minDist && tp-market>=minDist;
   return sl>entry && tp<entry && sl-market>=minDist && market-tp>=minDist;
  }

bool FPositionBlocksEntry(const ulong magic)
  {
   bool hedging=AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      if(PositionGetTicket(i)==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(!hedging || (ulong)PositionGetInteger(POSITION_MAGIC)==magic) return true;
     }
   return false;
  }

bool FOpenSignal(FSetup &s,const double riskUSD,const double tp2RR,
                 const ulong magicBase,const int deviation)
  {
   if(FMonthlyEntryBlocked())
     { Print("Entry skipped: monthly profit target reached or history unavailable");return false; }
   if(FPositionBlocksEntry(magicBase+(ulong)s.id))
     { Print("Entry skipped: position conflict on ",_Symbol);return false; }
   MqlTick tick;if(!SymbolInfoTick(_Symbol,tick)) return false;
   int dir=s.signalBuy?1:s.signalSell?-1:0;if(dir==0) return false;
   ENUM_ORDER_TYPE side=dir==1?ORDER_TYPE_BUY:ORDER_TYPE_SELL;
   double entry=dir==1?tick.ask:tick.bid;
   double sl=FTickAligned(s.originalSL,-dir);
   double riskDist=(entry-sl)*dir;
   if(riskDist<=0) { Print("Entry skipped: SL invalid at market price");return false; }
   double tp=FTickAligned(entry+dir*riskDist*tp2RR,dir);
   if(!FStopsAllowed(dir,entry,sl,tp)) { Print("Entry skipped: broker stop level");return false; }
   double budget=FUSDBudgetInAccount(riskUSD);
   double volume=FVolumeForRisk(side,entry,sl,budget);
   if(volume<=0) { Print("Entry skipped: no risk-compliant volume (or insufficient margin)");return false; }
   g_trade.SetExpertMagicNumber(magicBase+(ulong)s.id);
   g_trade.SetDeviationInPoints(deviation);
   g_trade.SetTypeFillingBySymbol(_Symbol);
   string comment="FABC-"+FSetupName(s.id);
   bool sent=dir==1?g_trade.Buy(volume,_Symbol,0,sl,tp,comment):
                    g_trade.Sell(volume,_Symbol,0,sl,tp,comment);
   if(!sent || (g_trade.ResultRetcode()!=TRADE_RETCODE_DONE && g_trade.ResultRetcode()!=TRADE_RETCODE_DONE_PARTIAL))
     { Print("Entry rejected: ",g_trade.ResultRetcode()," ",g_trade.ResultRetcodeDescription());return false; }
   ulong ticket=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong p=PositionGetTicket(i);
      if(p>0 && PositionGetString(POSITION_SYMBOL)==_Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==magicBase+(ulong)s.id) { ticket=p;break; }
     }
   if(ticket==0) { Print("Fill acknowledged but position not found; inspect terminal history");return false; }
   PositionSelectByTicket(ticket);
   double actualEntry=PositionGetDouble(POSITION_PRICE_OPEN);
   double actualVolume=PositionGetDouble(POSITION_VOLUME);
   double actualSL=PositionGetDouble(POSITION_SL);
   double actualRisk=FMoneyRisk(side,actualVolume,actualEntry,actualSL);
   double actualTP=FTickAligned(actualEntry+dir*MathAbs(actualEntry-actualSL)*tp2RR,dir);
   if(actualRisk<0 || actualRisk>budget+1e-6)
     {
      Print("Actual risk exceeds budget; closing position ",ticket," risk=",actualRisk," budget=",budget);
      if(!g_trade.PositionClose(ticket)) Print("Emergency close failed: ",g_trade.ResultRetcodeDescription());
      return false;
     }
   if(MathAbs(PositionGetDouble(POSITION_TP)-actualTP)>=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE))
     {
      if(!g_trade.PositionModify(ticket,actualSL,actualTP) || g_trade.ResultRetcode()!=TRADE_RETCODE_DONE)
        {
         Print("Actual-entry TP correction failed; closing position ",ticket,": ",g_trade.ResultRetcodeDescription());
         if(!g_trade.PositionClose(ticket)) Print("Emergency close failed: ",g_trade.ResultRetcodeDescription());
         return false;
        }
     }
   PrintFormat("OPEN id=%I64u %s %s entry=%.*f SL=%.*f distPts=%.1f riskUSD=%.2f lots=%.8f estRiskAccount=%.2f TP2=%.*f BE=no",
               ticket,_Symbol,dir==1?"BUY":"SELL",_Digits,actualEntry,_Digits,actualSL,
               MathAbs(actualEntry-actualSL)/_Point,riskUSD,actualVolume,actualRisk,
               _Digits,actualTP);
   return true;
  }

struct FPositionState
  {
   long id;
   double entry,initialSL,tp2;
   bool beTriggered;
  };

string FStateKey(const long id,const string field)
  { return "FABC."+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"."+IntegerToString(id)+"."+field; }
string FBEKey(const long id)
  { return "FABC.BE."+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"."+IntegerToString(id); }

void FSaveState(const FPositionState &state)
  {
   GlobalVariableSet(FStateKey(state.id,"E"),state.entry);
   GlobalVariableSet(FStateKey(state.id,"S"),state.initialSL);
   GlobalVariableSet(FStateKey(state.id,"T2"),state.tp2);
   GlobalVariableSet(FStateKey(state.id,"B"),state.beTriggered?1.0:0.0);
   GlobalVariablesFlush();
  }

void FClearState(const long id)
  {
   GlobalVariableDel(FStateKey(id,"E"));GlobalVariableDel(FStateKey(id,"S"));
   GlobalVariableDel(FStateKey(id,"V"));GlobalVariableDel(FStateKey(id,"T1"));
   GlobalVariableDel(FStateKey(id,"T2"));GlobalVariableDel(FStateKey(id,"P"));
   GlobalVariableDel(FStateKey(id,"B"));
   GlobalVariableDel(FStateKey(id,"W"));
   GlobalVariableDel(FStateKey(id,"U"));GlobalVariableDel(FStateKey(id,"R"));
   GlobalVariableDel(FBEKey(id));
   GlobalVariablesFlush();
  }

bool FLoadState(const ulong ticket,const double tp2RR,FPositionState &state)
  {
   if(!PositionSelectByTicket(ticket)) return false;
   state.id=PositionGetInteger(POSITION_IDENTIFIER);
   string base=FStateKey(state.id,"E");
   if(GlobalVariableCheck(base) && GlobalVariableCheck(FStateKey(state.id,"S")) &&
      GlobalVariableCheck(FStateKey(state.id,"T2")))
     {
      state.entry=GlobalVariableGet(base);
      state.initialSL=GlobalVariableGet(FStateKey(state.id,"S"));
      state.tp2=GlobalVariableGet(FStateKey(state.id,"T2"));
      int loadedDir=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?1:-1;
      double loadedSL=PositionGetDouble(POSITION_SL);
      state.beTriggered=(GlobalVariableCheck(FStateKey(state.id,"B")) &&
                         GlobalVariableGet(FStateKey(state.id,"B"))>0.5) ||
                        (loadedSL>0 && (loadedDir==1?loadedSL>=state.entry:loadedSL<=state.entry));
      return state.entry>0 && state.initialSL>0 && state.tp2>0;
     }
   state.entry=PositionGetDouble(POSITION_PRICE_OPEN);
   state.initialSL=PositionGetDouble(POSITION_SL);
   if(HistorySelectByPosition(state.id))
     {
      for(int d=0;d<HistoryDealsTotal();d++)
        {
         ulong deal=HistoryDealGetTicket(d);
         long kind=HistoryDealGetInteger(deal,DEAL_ENTRY);
         if(kind==DEAL_ENTRY_IN)
           {
            double firstSL=HistoryDealGetDouble(deal,DEAL_SL);
            if(firstSL>0) state.initialSL=firstSL;
            break;
           }
        }
     }
   int dir=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?1:-1;
   double risk=(state.entry-state.initialSL)*dir;
   if(risk<=0 || tp2RR<=1.0) return false;
   state.tp2=FTickAligned(state.entry+dir*risk*tp2RR,dir);
   double currentSL=PositionGetDouble(POSITION_SL);
   state.beTriggered=currentSL>0 &&
                     (dir==1?currentSL>=state.entry:currentSL<=state.entry);
   FSaveState(state);
   return true;
  }

void FManagePositions(const ulong magicBase,const double tp2RR,
                      const int deviation)
  {
   MqlTick tick;if(!SymbolInfoTick(_Symbol,tick)) return;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
      if(magic<magicBase || magic>magicBase+2) continue;
      FPositionState state;
      if(!FLoadState(ticket,tp2RR,state)) continue;
      int dir=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?1:-1;
      double market=dir==1?tick.bid:tick.ask;
      double bePrice=state.entry+(state.entry-state.initialSL);
      if(!state.beTriggered && (dir==1?market>=bePrice:market<=bePrice))
        {
         state.beTriggered=true;FSaveState(state);
         Print("1R reached; moving SL to entry id=",ticket);
        }
      if(!PositionSelectByTicket(ticket)) continue;
      double sl=PositionGetDouble(POSITION_SL),tp=PositionGetDouble(POSITION_TP);
      if(dir==1?market>=state.tp2:market<=state.tp2)
        {
         g_trade.SetExpertMagicNumber(magic);
         if(g_trade.PositionClose(ticket,(ulong)deviation) &&
            g_trade.ResultRetcode()==TRADE_RETCODE_DONE && !PositionSelectByTicket(ticket))
            Print("TP2 full position closed id=",ticket);
         else Print("TP2 close awaiting broker confirmation id=",ticket,
                    " retcode=",g_trade.ResultRetcode());
         continue;
        }
      if(!(state.beTriggered || GlobalVariableCheck(FBEKey(state.id)))) continue;
      double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
      bool beSet=dir==1?sl>=state.entry:sl<=state.entry;
      bool tpSet=MathAbs(tp-state.tp2)<tickSize;
      if(beSet && tpSet) continue;
      // If the quote crosses entry before the broker accepts BE, exit the
      // position instead of leaving it exposed to the original SL.
      if(state.beTriggered && !beSet &&
         (dir==1?market<=state.entry:market>=state.entry))
        {
         g_trade.SetExpertMagicNumber(magic);
         if(g_trade.PositionClose(ticket,(ulong)deviation) &&
            g_trade.ResultRetcode()==TRADE_RETCODE_DONE && !PositionSelectByTicket(ticket))
            Print("Position exited near breakeven id=",ticket);
         else Print("Breakeven close awaiting broker confirmation id=",ticket,
                    " retcode=",g_trade.ResultRetcode());
         continue;
        }
      double minDist=MathMax((int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL),
                             (int)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL))*_Point;
      if(!beSet && (dir==1?market-state.entry<minDist:state.entry-market<minDist)) continue;
      g_trade.SetExpertMagicNumber(magic);
      if(g_trade.PositionModify(ticket,NormalizeDouble(state.entry,_Digits),state.tp2) &&
         g_trade.ResultRetcode()==TRADE_RETCODE_DONE && PositionSelectByTicket(ticket) &&
         MathAbs(PositionGetDouble(POSITION_SL)-state.entry)<tickSize &&
         MathAbs(PositionGetDouble(POSITION_TP)-state.tp2)<tickSize)
         Print("BREAKEVEN confirmed id=",ticket," entry=",state.entry,
               " remaining=",PositionGetDouble(POSITION_VOLUME));
      else Print("BREAKEVEN FAILED id=",ticket," retcode=",g_trade.ResultRetcode());
     }
  }

void FProtectOlderPositionsOnNewEntry(const MqlRates &closedBar,
                                      const ulong newMagic,const ulong magicBase)
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
      if(magic<magicBase || magic>magicBase+2 || magic==newMagic) continue;
      int dir=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?1:-1;
      double entry=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL);
      if((closedBar.close-entry)*dir<=0 || (dir==1?sl>=entry:sl<=entry)) continue;
      string key=FBEKey(PositionGetInteger(POSITION_IDENTIFIER));
      if(!GlobalVariableCheck(key))
        {
         GlobalVariableSet(key,(double)closedBar.time);
         Print("CROSS-SESSION BE armed id=",ticket," by magic=",newMagic);
        }
     }
  }
#endif


input bool EnableA=true;
input bool EnableB=true;
input bool EnableC=true;
input int SwingStrength=2;
input int MinGapTicks=1;
input int MaxAreas=60;
input int AreaLifetimeHours=48;
input int BrokerUTCOffsetOverride=99; // 99 = automatic Vantage GMT+2/+3
input int HistoryBars=1500;
input bool ShowAreas=true;
input bool ShowTradeLevels=true;
input bool ShowDashboard=true;
input bool ShowEvents=false;
input bool ShowPreTapAudit=true;
input double RiskPerTradeUSD=100.0;
input double TP2_RR=2.0;
// input bool EnableMonthlyProfitLimit=true; // Temporarily paused for full backtests.
const bool EnableMonthlyProfitLimit=false;
input double MonthlyProfitTarget=150.0;
input ulong MagicBase=26012000;
input int MaxDeviationPoints=20;

FSetup g_setups[3];
FArea g_areas[3][150];
int g_areaCount[3];
datetime g_lastBar=0;
int g_monthKey=0;
datetime g_monthStart=0,g_nextMonthStart=0;
double g_monthNet=0;
bool g_monthLocked=false,g_monthHistoryReady=false,g_monthCloseAll=false;

string FMonthlyLockKey(const int monthKey)
  {
   return "FABC.MPL."+IntegerToString((long)AccountInfoInteger(ACCOUNT_LOGIN))+"."+
          IntegerToString((long)MagicBase)+"."+IntegerToString(monthKey);
  }

bool FMonthlyDealType(const ENUM_DEAL_TYPE type)
  {
   return type==DEAL_TYPE_BUY || type==DEAL_TYPE_SELL ||
          type==DEAL_TYPE_COMMISSION || type==DEAL_TYPE_COMMISSION_DAILY ||
          type==DEAL_TYPE_COMMISSION_MONTHLY || type==DEAL_TYPE_COMMISSION_AGENT_DAILY ||
          type==DEAL_TYPE_COMMISSION_AGENT_MONTHLY;
  }

void FCancelMonthlyPendingEntries()
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong ticket=OrderGetTicket(i);
      if(ticket==0) continue;
      ulong magic=(ulong)OrderGetInteger(ORDER_MAGIC);
      if(magic<MagicBase || magic>MagicBase+2) continue;
      ENUM_ORDER_TYPE type=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(type!=ORDER_TYPE_BUY_LIMIT && type!=ORDER_TYPE_SELL_LIMIT &&
         type!=ORDER_TYPE_BUY_STOP && type!=ORDER_TYPE_SELL_STOP &&
         type!=ORDER_TYPE_BUY_STOP_LIMIT && type!=ORDER_TYPE_SELL_STOP_LIMIT) continue;
      if(!g_trade.OrderDelete(ticket) || g_trade.ResultRetcode()!=TRADE_RETCODE_DONE)
         PrintFormat("Monthly lock: pending order %I64u cancellation failed: %s",
                     ticket,g_trade.ResultRetcodeDescription());
     }
  }

bool FMonthlyRefresh(const bool force)
  {
   if(!EnableMonthlyProfitLimit) return true;
   datetime now=TimeTradeServer();
   if(now<=0) now=TimeCurrent();
   if(now<=0) { g_monthHistoryReady=false;return false; }
   MqlDateTime d;TimeToStruct(now,d);
   int key=d.year*100+d.mon;
   string lockKey=FMonthlyLockKey(key);
   double savedLock=0;
   bool changed=key!=g_monthKey;
   if(changed)
     {
      g_monthKey=key;
      d.day=1;d.hour=0;d.min=0;d.sec=0;
      g_monthStart=StructToTime(d);
      if(++d.mon>12) { d.mon=1;d.year++; }
      g_nextMonthStart=StructToTime(d);
      g_monthNet=0;
      g_monthLocked=GlobalVariableGet(lockKey,savedLock);
      g_monthCloseAll=g_monthLocked && savedLock>=2.0;
      g_monthHistoryReady=false;
     }
   else if(GlobalVariableGet(lockKey,savedLock))
     {
      g_monthLocked=true;
      if(savedLock>=2.0) g_monthCloseAll=true;
     }
   else if(g_monthLocked)
     {
      if(GlobalVariableSet(lockKey,g_monthCloseAll?2.0:1.0)==0)
         Print("Monthly lock persistence failed: ",GetLastError());
      else GlobalVariablesFlush();
     }
   if(force || changed || !g_monthHistoryReady)
     {
      if(!HistorySelect(g_monthStart,now))
        {
         g_monthHistoryReady=false;
         if(g_monthLocked) FCancelMonthlyPendingEntries();
         return false;
        }
      double net=0;
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         if(deal==0) continue;
         ulong magic=(ulong)HistoryDealGetInteger(deal,DEAL_MAGIC);
         if(magic<MagicBase || magic>MagicBase+2) continue;
         ENUM_DEAL_TYPE type=(ENUM_DEAL_TYPE)HistoryDealGetInteger(deal,DEAL_TYPE);
         if(!FMonthlyDealType(type)) continue;
         net+=HistoryDealGetDouble(deal,DEAL_PROFIT)+
              HistoryDealGetDouble(deal,DEAL_COMMISSION)+
              HistoryDealGetDouble(deal,DEAL_SWAP)+
              HistoryDealGetDouble(deal,DEAL_FEE);
        }
      g_monthNet=net;
      g_monthHistoryReady=true;
      if(!g_monthLocked && net>=MonthlyProfitTarget)
        {
         g_monthLocked=true;
         if(GlobalVariableSet(lockKey,1.0)==0)
            Print("Monthly lock persistence failed: ",GetLastError());
         else GlobalVariablesFlush();
         PrintFormat("Monthly profit target reached: %.2f / %.2f %s; entries locked until %s",
                     net,MonthlyProfitTarget,AccountInfoString(ACCOUNT_CURRENCY),
                     TimeToString(g_nextMonthStart,TIME_DATE|TIME_MINUTES));
        }
     }
   if(g_monthLocked) FCancelMonthlyPendingEntries();
   return g_monthHistoryReady;
  }

double FMonthlyOpenProfit()
  {
   double profit=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
      if(magic<MagicBase || magic>MagicBase+2) continue;
      profit+=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
     }
   return profit;
  }

void FMonthlyClosePositions()
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
      if(magic<MagicBase || magic>MagicBase+2) continue;
      string symbol=PositionGetString(POSITION_SYMBOL);
      g_trade.SetExpertMagicNumber(magic);
      g_trade.SetTypeFillingBySymbol(symbol);
      if(!g_trade.PositionClose(ticket,(ulong)MaxDeviationPoints) ||
         (g_trade.ResultRetcode()!=TRADE_RETCODE_DONE &&
          g_trade.ResultRetcode()!=TRADE_RETCODE_DONE_PARTIAL))
         PrintFormat("Monthly target close failed: position %I64u, %s",
                     ticket,g_trade.ResultRetcodeDescription());
      else PrintFormat("Monthly target close sent: position %I64u, %s",ticket,symbol);
     }
  }

void FMonthlyCheckOpenProfit()
  {
   if(!EnableMonthlyProfitLimit) return;
   if(g_monthCloseAll) { FMonthlyClosePositions();return; }
   if(!g_monthHistoryReady) return;
   if(g_monthLocked || PositionsTotal()==0) return;
   double openProfit=FMonthlyOpenProfit();
   if(g_monthNet+openProfit<MonthlyProfitTarget) return;
   g_monthLocked=true;
   g_monthCloseAll=true;
   if(GlobalVariableSet(FMonthlyLockKey(g_monthKey),2.0)==0)
      Print("Monthly close state persistence failed: ",GetLastError());
   else GlobalVariablesFlush();
   PrintFormat("Monthly target reached including open profit: realized %.2f + open %.2f >= %.2f %s; closing EA positions",
               g_monthNet,openProfit,MonthlyProfitTarget,AccountInfoString(ACCOUNT_CURRENCY));
   FCancelMonthlyPendingEntries();
   FMonthlyClosePositions();
  }

bool FMonthlyEntryBlocked()
  {
   if(!EnableMonthlyProfitLimit) return false;
   if(!FMonthlyRefresh(true)) return true;
   return g_monthLocked;
  }

string FMonthlyMoney(const double amount)
  {
   string currency=AccountInfoString(ACCOUNT_CURRENCY);
   if(currency=="USD") return "$"+DoubleToString(amount,2);
   return DoubleToString(amount,2)+" "+currency;
  }

string FMonthlyDashboard()
  {
   if(!EnableMonthlyProfitLimit) return "Monthly Profit Limit: DISABLED\n";
   string status=g_monthLocked?"TARGET REACHED":g_monthHistoryReady?"ACTIVE":"HISTORY UNAVAILABLE";
   double remaining=MathMax(0.0,MonthlyProfitTarget-g_monthNet);
   double percentage=MonthlyProfitTarget>0?100.0*g_monthNet/MonthlyProfitTarget:0.0;
   return "Monthly Profit Target: "+FMonthlyMoney(MonthlyProfitTarget)+"\n"+
          "Current Monthly Net Profit: "+FMonthlyMoney(g_monthNet)+"\n"+
          "Open EA Profit (estimate): "+FMonthlyMoney(FMonthlyOpenProfit())+"\n"+
          "Remaining Profit Target: "+FMonthlyMoney(remaining)+"\n"+
          "Target Achievement: "+DoubleToString(percentage,1)+"%\n"+
          "Monthly Trading Status: "+status+"\n"+
          "Next Trading Reset Date: "+TimeToString(g_nextMonthStart,TIME_DATE|TIME_MINUTES)+" server\n";
  }

void FResetEA()
  { for(int k=0;k<3;k++) { FInitSetup(g_setups[k],k);g_areaCount[k]=0; } }

int OnInit()
  {
   if(RiskPerTradeUSD<=0 || TP2_RR<=1.0 || MagicBase>ULONG_MAX-2 ||
      (EnableMonthlyProfitLimit && MonthlyProfitTarget<=0) ||
      SwingStrength<1 || SwingStrength>10 || MaxAreas<10 || MaxAreas>150 ||
      MinGapTicks<1 || MaxDeviationPoints<0)
      return INIT_PARAMETERS_INCORRECT;
   FResetEA();FDeleteObjects();
   FMonthlyRefresh(true);
   FMonthlyCheckOpenProfit();
   PrintFormat("FractalABC ready: symbol=%s chart=%s signals=M5 tradeAllowed=%s terminalAllowed=%s",
               _Symbol,EnumToString(_Period),
               AccountInfoInteger(ACCOUNT_TRADE_ALLOWED)?"yes":"no",
               TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)?"yes":"no");
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   // Keep historical signal drawings visible when a visual backtest finishes.
   if(!MQLInfoInteger(MQL_TESTER)) FDeleteObjects();
   Comment("");
  }

void FSyncPositions()
  {
   for(int k=0;k<3;k++) g_setups[k].tradeDir=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      ulong magic=(ulong)PositionGetInteger(POSITION_MAGIC);
      if(magic<MagicBase || magic>MagicBase+2) continue;
      int k=(int)(magic-MagicBase);
      g_setups[k].tradeDir=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?1:-1;
     }
  }

void FProcessEA(const MqlRates &bars[],const int i,const int total,const bool replay)
  {
   for(int k=0;k<3;k++)
     {
      if((k==0&&!EnableA)||(k==1&&!EnableB)||(k==2&&!EnableC)) continue;
      bool wasActive=g_setups[k].active;
      FSessionStep(g_setups[k],bars[i],BrokerUTCOffsetOverride);
      if(!replay && g_setups[k].thirdStart==bars[i].time)
         PrintFormat("SESSION START %s server=%s NY=%s offset=%d firstOK=%s secondOK=%s bias=%d",
                     FSetupName(k),TimeToString(bars[i].time),
                     TimeToString(FNewYork(bars[i].time,BrokerUTCOffsetOverride)),
                     FBrokerOffset(bars[i].time,BrokerUTCOffsetOverride),
                     g_setups[k].firstComplete?"yes":"no",
                     g_setups[k].secondComplete?"yes":"no",g_setups[k].bias);
      if(!replay && wasActive && !g_setups[k].active)
         PrintFormat("SESSION %s cycle=%d bias=%d areas=%d eligibleTaps=%d CISD=%d signals=%d",
                     FSetupName(k),g_setups[k].cycle,g_setups[k].bias,
                     g_setups[k].areasBuilt,g_setups[k].tapsSeen,
                     g_setups[k].cisdSeen,g_setups[k].count);
      if(replay && i>0) FTradeStep(g_setups[k],bars[i]);
      FUpdateAreas(g_setups[k],g_areas,g_areaCount[k],bars,i,total,SwingStrength,
                   MinGapTicks,MaxAreas,AreaLifetimeHours,BrokerUTCOffsetOverride);
      FSignalStep(g_setups[k],g_areas,g_areaCount[k],bars,i,total,SwingStrength,
                  BrokerUTCOffsetOverride);
      if(!replay && ShowPreTapAudit && g_setups[k].preTapAt==bars[i].time)
         PrintFormat("%s PRE-TAP CISD %s candidate=%s previous=%s largestInterval=%d min",
                     FSetupName(k),g_setups[k].preTapReason,
                     DoubleToString(g_setups[k].preTapCandidate,_Digits),
                     DoubleToString(g_setups[k].preTapPreviousClose,_Digits),
                     g_setups[k].preTapGapMinutes);
      if(!replay && (g_setups[k].signalBuy || g_setups[k].signalSell))
        {
         bool opened=false;
         // The first tick of the next M5 bar can arrive more than 60 seconds
         // late on a quiet symbol. Only reject a genuinely missed bar.
         if(i==total-2 && bars[total-1].time==bars[i].time+300)
            opened=FOpenSignal(g_setups[k],RiskPerTradeUSD,TP2_RR,MagicBase,MaxDeviationPoints);
         else Print("Stale signal skipped: ",TimeToString(bars[i].time));
         if(opened)
           {
            FManagePositions(MagicBase,TP2_RR,MaxDeviationPoints);
            FProtectOlderPositionsOnNewEntry(bars[i],MagicBase+(ulong)k,MagicBase);
            FManagePositions(MagicBase,TP2_RR,MaxDeviationPoints);
           }
         if(!opened)
           {
            // A signal is not a trade. Allow another valid setup in this session.
            g_setups[k].count=MathMax(0,g_setups[k].count-1);
            g_setups[k].tradeDir=0;
            g_setups[k].signalBuy=false;g_setups[k].signalSell=false;
            g_setups[k].status="Entry skipped; waiting for next setup";
           }
        }
      if(!replay)
         FDrawState(g_setups[k],g_areas,g_areaCount[k],ShowAreas,ShowTradeLevels,ShowEvents,ShowPreTapAudit,false);
     }
   if(replay)
     {
      bool newEntry=false;
      for(int k=0;k<3;k++)
         if(g_setups[k].signalBuy || g_setups[k].signalSell) newEntry=true;
      if(newEntry)
         for(int k=0;k<3;k++)
           {
            FSetup s=g_setups[k];
            if(s.tradeDir==0 || s.entryTime>=bars[i].time || s.activeSL==s.entry) continue;
            if((bars[i].close-s.entry)*s.tradeDir>0)
              { g_setups[k].activeSL=s.entry;g_setups[k].status="Cross-session SL to entry"; }
           }
     }
  }

void OnTick()
  {
   FMonthlyRefresh(false);
   FMonthlyCheckOpenProfit();
   FManagePositions(MagicBase,TP2_RR,MaxDeviationPoints);
   MqlRates bars[];ArraySetAsSeries(bars,false);
   int n=CopyRates(_Symbol,PERIOD_M5,0,MathMax(300,MathMin(HistoryBars,10000)),bars);
   if(n<10) return;
   int last=n-2;
   if(bars[last].time==g_lastBar) return;
   int prior=-1;
   if(g_lastBar!=0)
      for(int i=last-1;i>=0;i--)
         if(bars[i].time==g_lastBar) { prior=i;break; }
   if(prior<0)
     {
      FResetEA();
      for(int i=0;i<last;i++)
        {
         FProcessEA(bars,i,n,true);
         for(int k=0;k<3;k++)
            if(g_setups[k].signalBuy || g_setups[k].signalSell)
               FDrawState(g_setups[k],g_areas,g_areaCount[k],false,ShowTradeLevels,false,ShowPreTapAudit,false);
        }
      prior=last-1;
     }
   for(int i=prior+1;i<=last;i++)
     {
      FSyncPositions();
      FProcessEA(bars,i,n,false);
     }
   g_lastBar=bars[last].time;
   if(ShowDashboard) FDashboard(g_setups,BrokerUTCOffsetOverride);else Comment("");
  }

void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD || !HistoryDealSelect(trans.deal)) return;
   FMonthlyRefresh(true);
   string symbol=HistoryDealGetString(trans.deal,DEAL_SYMBOL);
   ulong magic=(ulong)HistoryDealGetInteger(trans.deal,DEAL_MAGIC);
   if(symbol!=_Symbol || magic<MagicBase || magic>MagicBase+2) return;
   long entry=HistoryDealGetInteger(trans.deal,DEAL_ENTRY);
   if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) return;
   long positionId=HistoryDealGetInteger(trans.deal,DEAL_POSITION_ID);
   bool stillOpen=false;
   for(int p=PositionsTotal()-1;p>=0;p--)
      if(PositionGetTicket(p)>0 && PositionGetInteger(POSITION_IDENTIFIER)==positionId)
        { stillOpen=true;break; }
   if(!stillOpen) FClearState(positionId);
   long reason=HistoryDealGetInteger(trans.deal,DEAL_REASON);
   double gross=0,net=0;
   if(HistorySelectByPosition(positionId))
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         ulong deal=HistoryDealGetTicket(i);
         double p=HistoryDealGetDouble(deal,DEAL_PROFIT);
         gross+=p;
         net+=p+HistoryDealGetDouble(deal,DEAL_COMMISSION)+
              HistoryDealGetDouble(deal,DEAL_SWAP)+HistoryDealGetDouble(deal,DEAL_FEE);
        }
   PrintFormat("%s positionId=%I64d deal=%I64u symbol=%s reason=%s gross=%.2f net=%.2f",
               stillOpen?"PARTIAL EXIT":"EXIT",positionId,trans.deal,symbol,
               EnumToString((ENUM_DEAL_REASON)reason),gross,net);
  }

