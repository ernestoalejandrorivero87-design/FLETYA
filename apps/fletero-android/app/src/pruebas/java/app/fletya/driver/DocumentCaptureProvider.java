package app.fletya.driver;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import java.io.File;
import java.io.FileNotFoundException;

public final class DocumentCaptureProvider extends ContentProvider {
    @Override public boolean onCreate() { return true; }
    private File file(Uri uri) {
        if (!"content".equals(uri.getScheme()) || ! (getContext().getPackageName()+".documentcapture").equals(uri.getAuthority()) || uri.getPathSegments().size()!=1 || !uri.getLastPathSegment().matches("[0-9a-f-]{36}\\.jpg"))
            throw new SecurityException("Invalid capture URI");
        return new File(new File(getContext().getCacheDir(),"document-capture"),uri.getLastPathSegment());
    }
    @Override public String getType(Uri uri) { file(uri); return "image/jpeg"; }
    @Override public ParcelFileDescriptor openFile(Uri uri,String mode) throws FileNotFoundException {
        File f=file(uri);
        if (!f.isFile()) throw new FileNotFoundException();
        return ParcelFileDescriptor.open(f,ParcelFileDescriptor.parseMode(mode));
    }
    @Override public Cursor query(Uri uri,String[] projection,String selection,String[] args,String sort) {
        File f=file(uri);
        String[] cols=projection==null?new String[]{OpenableColumns.DISPLAY_NAME,OpenableColumns.SIZE}:projection;
        MatrixCursor c=new MatrixCursor(cols);
        Object[] row=new Object[cols.length];
        for(int i=0;i<cols.length;i++) {
            if(OpenableColumns.DISPLAY_NAME.equals(cols[i])) row[i]=f.getName();
            else if(OpenableColumns.SIZE.equals(cols[i])) row[i]=f.length();
        }
        c.addRow(row); return c;
    }
    @Override public Uri insert(Uri uri,ContentValues values){throw new UnsupportedOperationException();}
    @Override public int update(Uri uri,ContentValues values,String selection,String[] args){throw new UnsupportedOperationException();}
    @Override public int delete(Uri uri,String selection,String[] args){throw new UnsupportedOperationException();}
}
