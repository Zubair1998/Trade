//+------------------------------------------------------------------+
//|                                              PulseDeskBias.mq4     |
//|  On-chart bias panel for MT4: RSI, MACD, trend bias + volatility   |
//|  risk flag. Mirrors the logic of the Pulse Desk web dashboard.    |
//|                                                                     |
//|  Install: copy this file into                                      |
//|    MT4 Data Folder > MQL4 > Indicators                              |
//|  then restart MT4 (or right-click Indicators list > Refresh) and   |
//|  drag "PulseDeskBias" onto any chart.                               |
//|                                                                     |
//|  This is a heuristic awareness tool, not a trading signal          |
//|  guaranteed to predict price direction.                            |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property strict

input int    RSI_Period        = 14;
input int    MACD_Fast         = 12;
input int    MACD_Slow         = 26;
input int    MACD_Signal       = 9;
input int    SMA_Fast          = 20;
input int    SMA_Slow          = 50;
input int    VolatilityLookback = 10;   // recent bars
input int    VolatilityBaseline  = 60;  // baseline bars for comparison
input bool   EnableAlerts       = true;
input int    AlertCooldownMins  = 15;

datetime lastAlertTime = 0;

int OnInit()
{
   IndicatorShortName("Pulse Desk Bias");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Compute a simple bias score from -3 to +3                         |
//+------------------------------------------------------------------+
int ComputeBiasScore(double &rsiOut, double &macdHistOut, double &smaFastOut, double &smaSlowOut)
{
   double rsi = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, 0);

   double macdMain   = iMACD(NULL, 0, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE, MODE_MAIN, 0);
   double macdSignal = iMACD(NULL, 0, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE, MODE_SIGNAL, 0);
   double macdHist   = macdMain - macdSignal;

   double smaFast = iMA(NULL, 0, SMA_Fast, 0, MODE_SMA, PRICE_CLOSE, 0);
   double smaSlow = iMA(NULL, 0, SMA_Slow, 0, MODE_SMA, PRICE_CLOSE, 0);
   double lastClose = iClose(NULL, 0, 0);

   rsiOut = rsi;
   macdHistOut = macdHist;
   smaFastOut = smaFast;
   smaSlowOut = smaSlow;

   int score = 0;
   if(rsi < 30) score += 1;
   else if(rsi > 70) score -= 1;

   if(macdHist > 0) score += 1; else score -= 1;

   if(lastClose > smaFast && smaFast > smaSlow) score += 1;
   else if(lastClose < smaFast && smaFast < smaSlow) score -= 1;

   return(score);
}

//+------------------------------------------------------------------+
//| Volatility ratio: recent avg range vs baseline avg range           |
//+------------------------------------------------------------------+
double ComputeVolatilityRatio()
{
   double recentSum = 0, baselineSum = 0;
   for(int i = 1; i <= VolatilityLookback; i++)
      recentSum += (iHigh(NULL,0,i) - iLow(NULL,0,i));
   for(int i = 1; i <= VolatilityBaseline; i++)
      baselineSum += (iHigh(NULL,0,i) - iLow(NULL,0,i));

   double avgRecent   = recentSum / VolatilityLookback;
   double avgBaseline = baselineSum / VolatilityBaseline;
   if(avgBaseline == 0) return(1.0);
   return(avgRecent / avgBaseline);
}

string BiasLabel(int score)
{
   if(score >= 2) return("BULLISH BIAS");
   if(score == 1) return("Mild bullish");
   if(score == -1) return("Mild bearish");
   if(score <= -2) return("BEARISH BIAS");
   return("Neutral");
}

string VolLabel(double ratio, color &col)
{
   if(ratio > 1.6){ col = clrCrimson; return("HIGH volatility (~" + DoubleToString(ratio,1) + "x)"); }
   if(ratio > 1.2){ col = clrOrange;  return("Elevated volatility (~" + DoubleToString(ratio,1) + "x)"); }
   col = clrLimeGreen;
   return("Normal volatility");
}

//+------------------------------------------------------------------+
//| Main loop                                                          |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const double &price[])
{
   double rsi, macdHist, smaFast, smaSlow;
   int score = ComputeBiasScore(rsi, macdHist, smaFast, smaSlow);
   double volRatio = ComputeVolatilityRatio();

   string biasText = BiasLabel(score);
   color volColor;
   string volText = VolLabel(volRatio, volColor);

   color biasColor = clrSilver;
   if(score >= 2) biasColor = clrLimeGreen;
   else if(score == 1) biasColor = clrYellowGreen;
   else if(score == -1) biasColor = clrOrange;
   else if(score <= -2) biasColor = clrCrimson;

   string panelText =
      "Pulse Desk Bias  [" + Symbol() + "]\n" +
      "RSI(" + IntegerToString(RSI_Period) + "): " + DoubleToString(rsi,1) + "\n" +
      "MACD hist: " + DoubleToString(macdHist,5) + "\n" +
      "SMA" + IntegerToString(SMA_Fast) + " / SMA" + IntegerToString(SMA_Slow) + ": " +
         DoubleToString(smaFast,Digits) + " / " + DoubleToString(smaSlow,Digits) + "\n" +
      "Bias: " + biasText + "\n" +
      "Risk: " + volText + "\n" +
      "(Heuristic only — not a trade signal)";

   Comment(panelText);

   // Optional alert on high volatility or strong bias flip
   if(EnableAlerts)
   {
      datetime now = TimeCurrent();
      bool cooldownOver = (now - lastAlertTime) >= AlertCooldownMins * 60;
      if(cooldownOver && (volRatio > 1.6 || score >= 2 || score <= -2))
      {
         string alertMsg = Symbol() + ": " + biasText + " | " + volText;
         Alert(alertMsg);
         lastAlertTime = now;
      }
   }

   return(rates_total);
}

void OnDeinit(const int reason)
{
   Comment("");
}
