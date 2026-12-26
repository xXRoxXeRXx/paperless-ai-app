"""Writes the made-up demo letters (PDF and thumbnail). See README.md."""
import os

import fitz  # PyMuPDF

R='assets/fonts/Roboto-Regular.ttf'; B='assets/fonts/Roboto-Bold.ttf'
O='build/readme_screenshots/data'
os.makedirs(O,exist_ok=True)
# id, sender, title, date, rgb, intro, rows, total, closing
D=[
(1,'Northwind Energy','Electricity bill November','28 November 2026','1f5fe0',['Thank you for being our customer. Below is your statement for the','billing period 1 to 30 November 2026.'],[('Base fee','$12.50'),('Energy, 284 kWh','$62.48'),('Grid charge','$9.22')],('Total due','$84.20'),'Please pay by 3 December 2026.'),
(2,'Lakeside Insurance','Home insurance renewal 2027','25 November 2026','12805c',['Your home insurance renews on 1 January 2027. Your cover stays the','same as last year.'],[('Building','$198.00'),('Contents','$86.00'),('Glass cover','$28.00')],('Premium 2027','$312.00'),'Please pay by 18 December 2026.'),
(3,'Maple Dental','Dental check-up invoice','21 November 2026','d9772b',['Thank you for your visit on 19 November 2026. We charged the','following treatments.'],[('Check-up','$45.00'),('Cleaning','$60.00')],('Total','$105.00'),'Your follow-up is on 15 December 2026 at 09:30.'),
(4,'City of Brookfield','Property tax assessment 2026','18 November 2026','6b4bc4',['The property tax for 12 Sample Street has been assessed as shown','below. Keep this notice for your records.'],[('Assessed value','$184,000'),('Rate','0.42 %')],('Annual tax','$772.80'),'The next instalment is due on 15 January 2027.'),
(5,'Fernway Internet','Fiber internet contract','12 November 2026','c2385a',['Welcome to Fernway. This letter confirms your contract and the','services you ordered.'],[('Fiber 500','$39.90'),('Router rental','$4.00')],('Per month','$43.90'),'The contract renews unless you cancel by 5 December 2026.'),
(6,'Oakridge School',"Parents\u2019 evening minutes",'9 November 2026','1b7f9c',['Thank you for joining us. These are the topics we discussed and','the dates to remember.'],[('Winter concert','8 December'),('Winter break','21 December'),('Museum trip','14 January')],None,'The winter concert starts at 17:00 in the main hall.'),
(7,'Juniper Bikes','Bicycle service receipt','4 November 2026','4d7c1f',['Your bicycle is ready. We replaced the worn parts and checked','the brakes.'],[('Service','$55.00'),('Brake pads','$18.00'),('Chain','$24.00')],('Paid','$97.00'),'Thank you for your visit.'),
(8,'Harbor Property','Rental agreement garage','27 October 2026','37507a',['This agreement covers garage no. 14 at Harbor Lane, starting on','1 November 2026.'],[('Rent per month','$75.00'),('Deposit','$150.00')],None,'Either side may end it with three months\u2019 notice.'),
(9,'City of Brookfield','Resident parking permit','19 October 2026','6b4bc4',['Your application was approved. Please place the permit behind','the windscreen.'],[('Zone','B'),('Valid until','31 October 2027')],('Fee paid','$30.00'),'You can renew the permit online.'),
(10,'Lakeside Insurance','Travel insurance policy','8 October 2026','12805c',['This policy covers you and your family on all trips of up to','45 days.'],[('Medical','included'),('Cancellation','included')],('Premium','$48.00'),'The policy expires on 31 January 2027.'),
]
for id,s,t,d,c,intro,rows,total,close in D:
    col=tuple(int(c[i:i+2],16)/255 for i in(0,2,4)); light=tuple(1-(1-x)*.13 for x in col)
    ink=(.11,.12,.15); grey=(.45,.47,.52)
    doc=fitz.open(); p=doc.new_page(width=420,height=594)
    p.insert_font('R',R); p.insert_font('B',B)
    T=lambda x,y,s_,f='R',z=11,k=ink:p.insert_text((x,y),s_,fontname=f,fontsize=z,color=k)
    p.draw_rect((0,0,420,10),color=None,fill=col)
    p.draw_rect((34,38,60,64),color=None,fill=col,radius=.25); T(70,57,s,'B',15)
    for i,l in enumerate(['Alex Morgan','12 Sample Street','12345 Exampleton']): T(34,100+i*15,l,k=grey)
    w=fitz.Font(fontfile=R).text_length(d,11); T(386-w,100,d,k=grey)
    T(34,178,t,'B',19); T(34,212,'Dear Alex,')
    for i,l in enumerate(intro): T(34,236+i*16,l)
    y=282; p.draw_rect((34,y,386,y+26),color=None,fill=light); T(44,y+17,'Description','B'); T(300,y+17,'Details' if total is None or id in(4,9,10) else 'Amount','B'); y+=26
    for a,b in rows:
        T(44,y+21,a); T(300,y+21,b); y+=33; p.draw_line((34,y),(386,y),color=(.88,.89,.92),width=.8)
    if total: T(44,y+28,total[0],'B',13.5); T(300,y+28,total[1],'B',13.5); y+=38
    T(34,y+34,close); T(34,y+68,'Kind regards,'); T(34,y+84,s,k=grey)
    p.draw_line((34,555),(386,555),color=(.88,.89,.92),width=.8); T(34,571,s,z=8.5,k=grey)
    doc.save(f'{O}/{id}.pdf',garbage=4,deflate=True)
    p.get_pixmap(dpi=110).save(f'{O}/{id}.png')
