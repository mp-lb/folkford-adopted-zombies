import bpy,numpy as np,sys,glob
fs=sys.argv[sys.argv.index('--')+1:];o=fs.pop(0);t=[]
for f in fs:
    im=bpy.data.images.load(f);w,h=im.size;a=np.array(im.pixels[:],np.float32).reshape(h,w,4)[::2,::2];t.append(a)
c=4;rows=[np.concatenate((t[i:i+c]+[np.zeros_like(t[0])]*c)[:c],1) for i in range(0,len(t),c)]
a=np.concatenate(rows[::-1],0);im=bpy.data.images.new('s',a.shape[1],a.shape[0]);im.pixels.foreach_set(a.ravel());im.filepath_raw=o;im.file_format='PNG';im.save()
