// Синтез звуків атмосфери (дощ, річка, вогонь, вітер, грім) — моно 44.1 кГц, сирі float32 у stdout.
// gcc -O3 -o gen gen.c -lm ; ./gen <kind> <seconds> <seed> > out.f32
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>
static unsigned long long st=88172645463325252ULL;
static double rnd(){ st^=st<<13; st^=st>>7; st^=st<<17; return (st>>11)*(1.0/9007199254740992.0); }
static double nrm(){ return rnd()*2-1; }
int main(int c,char**v){
  const char*k=v[1]; double secs=atof(v[2]); st+=atoi(v[3])*7919ULL;
  int sr=44100,n=(int)(secs*sr); float*o=calloc(n,sizeof(float));
  double lp=0,lp2=0,bp1=0,bp2=0,pink[7]={0},env=0;
  if(!strcmp(k,"rain")){
    for(int i=0;i<n;i++){ double w=nrm();
      pink[0]=0.99886*pink[0]+w*0.0555179; pink[1]=0.99332*pink[1]+w*0.0750759; pink[2]=0.96900*pink[2]+w*0.1538520;
      pink[3]=0.86650*pink[3]+w*0.3104856; pink[4]=0.55000*pink[4]+w*0.5329522; pink[5]=-0.7616*pink[5]-w*0.0168980;
      double p=pink[0]+pink[1]+pink[2]+pink[3]+pink[4]+pink[5]+w*0.5362; pink[6]=w*0.115926;
      lp2+=0.03*(p-lp2); lp+= 0.55*((p-lp2)-lp); o[i]=(float)(lp*0.11);
    }
    int drops=(int)(secs*90);
    for(int d=0;d<drops;d++){ int at=(int)(rnd()*n); double f=2500+rnd()*5000, a=0.05+rnd()*0.12, dec=0.002+rnd()*0.004;
      for(int j=0;j<(int)(sr*0.03)&&at+j<n;j++){ double t=j/(double)sr; o[at+j]+=(float)(a*exp(-t/dec)*sin(2*M_PI*f*t)*(0.5+0.5*nrm())); } }
  } else if(!strcmp(k,"river")){
    for(int i=0;i<n;i++){ double w=nrm(); lp+=0.02*(w-lp); lp2+=0.15*(w-lp2);
      double mod=0.7+0.3*sin(2*M_PI*i/(double)sr*0.37)*sin(2*M_PI*i/(double)sr*0.13+1.0);
      o[i]=(float)((lp*2.6+ lp2*0.18)*mod); }
    int g=(int)(secs*14);
    for(int d=0;d<g;d++){ int at=(int)(rnd()*n); double f=300+rnd()*700, a=0.03+rnd()*0.05, len=0.04+rnd()*0.08;
      for(int j=0;j<(int)(sr*len)&&at+j<n;j++){ double t=j/(double)sr; double ff=f*(1+t*6);
        o[at+j]+=(float)(a*sin(M_PI*t/len)*sin(2*M_PI*ff*t)); } }
  } else if(!strcmp(k,"fire")){
    for(int i=0;i<n;i++){ double w=nrm(); lp+=0.01*(w-lp); lp2+=0.08*(w-lp2);
      double fl=0.75+0.25*sin(2*M_PI*i/(double)sr*0.8+sin(i/(double)sr*2.3));
      o[i]=(float)((lp*3.0+lp2*0.10)*fl); }
    int cr=(int)(secs*26);
    for(int d=0;d<cr;d++){ int at=(int)(rnd()*n); double a=0.08+rnd()*0.35, dec=0.0006+rnd()*0.002; int burst=1+(int)(rnd()*3);
      for(int b=0;b<burst;b++){ int off=at+(int)(rnd()*sr*0.02);
        double cl=0; for(int j=0;j<(int)(sr*0.012)&&off+j<n;j++){ double t=j/(double)sr; cl+=0.35*(nrm()-cl); o[off+j]+=(float)(a*1.8*exp(-t/dec)*cl); } } }
  } else if(!strcmp(k,"wind")){
    for(int i=0;i<n;i++){ double t=i/(double)sr; lp+=0.18*(nrm()-lp); double w=lp*2.2;
      double sweep=0.5+0.5*sin(2*M_PI*t*0.11)*sin(2*M_PI*t*0.047+0.7);
      double f=180+620*sweep; double q=0.92; double fc=2*sin(M_PI*f/sr);
      bp1+=fc*bp2; double hp=w-bp1-q*bp2; bp2+=fc*hp;   // state-variable bandpass
      o[i]=(float)(bp2*(0.25+0.75*sweep)*0.5); }
  } else if(!strcmp(k,"thunder")){
    for(int i=0;i<n;i++){ double t=i/(double)sr; double w=nrm(); lp+=0.035*(w-lp); lp2+=0.012*(lp-lp2);
      double e = (t<0.08? t/0.08 : exp(-(t-0.08)/1.4));
      double rum = 0.6+0.4*sin(2*M_PI*t*3.1)*sin(2*M_PI*t*1.3);
      double crack = t<0.5? lp*1.6*exp(-t/0.12) : 0;
      o[i]=(float)((lp2*5.0*rum + lp*1.6)*e + crack); }
  }
  // нормалізація
  double mx=1e-9; for(int i=0;i<n;i++) if(fabs(o[i])>mx) mx=fabs(o[i]);
  double g=0.8/mx; for(int i=0;i<n;i++) o[i]*=g;
  fwrite(o,sizeof(float),n,stdout); return 0;
}
